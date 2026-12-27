// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {IERC20} from "../src/lib/Base.sol";
import {AgentRegistry} from "../src/AgentRegistry.sol";
import {LendingPool} from "../src/LendingPool.sol";
import {CreditManager} from "../src/CreditManager.sol";
import {ComputeEscrow} from "../src/ComputeEscrow.sol";
import {JobBoard, IAgentRegistryLike, ICreditManagerLike} from "../src/JobBoard.sol";

/// @notice Deploys every Otterly contract on Robinhood Chain, paid in USDG.
/// Env:
///   PRIVATE_KEY  deployer key (becomes the owner)
///   OPERATOR     address of the compute server's wallet (settles GPU sessions); must differ from the deployer
///   TREASURY     receives the creator fee and GPU payments (defaults to the deployer)
///   NEW_OWNER    optional; starts a two-step ownership handover to this address
///   KEEP_ESCROW  optional; an already deployed ComputeEscrow to keep (skips deploying a new one)
contract DeployRobinhood is Script {
    uint256 constant ROBINHOOD = 4663;
    address constant USDG = 0x5fc5360D0400a0Fd4f2af552ADD042D716F1d168; // Paxos-issued USDG (Global Dollar) on Robinhood Chain

    function run() external {
        require(block.chainid == ROBINHOOD, "Robinhood Chain mainnet only");
        require(IERC20(USDG).decimals() == 6, "unexpected USDG decimals");
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(pk);
        address operator = vm.envAddress("OPERATOR");
        address treasury = vm.envOr("TREASURY", deployer);
        address newOwner = vm.envOr("NEW_OWNER", address(0));
        address keepEscrow = vm.envOr("KEEP_ESCROW", address(0));
        require(operator != deployer, "use a separate wallet for OPERATOR");

        vm.startBroadcast(pk);
        AgentRegistry registry = new AgentRegistry(deployer);
        LendingPool pool = new LendingPool(IERC20(USDG), deployer);
        CreditManager cm = new CreditManager(IERC20(USDG), registry, pool, treasury, deployer);
        registry.setManager(address(cm));
        pool.setManager(address(cm));
        ComputeEscrow esc = keepEscrow != address(0)
            ? ComputeEscrow(keepEscrow)
            : new ComputeEscrow(IERC20(USDG), treasury, operator, deployer);
        JobBoard board = new JobBoard(IERC20(USDG), IAgentRegistryLike(address(registry)), ICreditManagerLike(address(cm)), treasury, deployer);
        if (newOwner != address(0)) {
            registry.transferOwnership(newOwner);
            pool.transferOwnership(newOwner);
            cm.transferOwnership(newOwner);
            if (keepEscrow == address(0)) esc.transferOwnership(newOwner);
            board.transferOwnership(newOwner);
        }
        vm.stopBroadcast();

        console2.log("Chain         ", block.chainid);
        console2.log("USDG          ", USDG);
        console2.log("AgentRegistry ", address(registry));
        console2.log("LendingPool   ", address(pool));
        console2.log("CreditManager ", address(cm));
        console2.log("ComputeEscrow ", address(esc));
        console2.log("JobBoard      ", address(board));
        console2.log("Operator      ", operator);
        console2.log("Treasury      ", treasury);
        console2.log("Owner         ", deployer);
    }
}
