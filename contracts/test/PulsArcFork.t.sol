// SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

import {Test} from "forge-std/Test.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {PulsMarketFactory, IUSDCBlocklist} from "../src/PulsMarketFactory.sol";

/// @notice Read-only RPC fork. vm.deal and all transactions affect only the local
/// Arc EVM. No private key, broadcast, or real participant funds are involved.
/// Run with ARC_MAINNET_RPC=https://rpc.mainnet.arc.io arc-forge test
/// --network arc --match-contract PulsArcForkTest. Skipped when RPC is unset.
contract PulsArcForkTest is Test {
    address internal constant USDC = 0x3600000000000000000000000000000000000000;
    IERC20Metadata internal token = IERC20Metadata(USDC);
    PulsMarketFactory internal factory;
    address internal yesBettor;
    address internal noBettor;
    address internal treasury;
    bool internal forkEnabled;

    modifier onFork() {
        if (!forkEnabled) vm.skip(true, "Set ARC_MAINNET_RPC to run read-only Arc mainnet fork tests");
        _;
    }

    function setUp() public {
        string memory rpc = vm.envOr("ARC_MAINNET_RPC", string(""));
        if (bytes(rpc).length == 0) return;
        vm.createSelectFork(rpc);
        forkEnabled = true;
        assertEq(block.chainid, 5042, "wrong chain: mainnet fork required");
        yesBettor = makeAddr("puls-arc-fork-yes");
        noBettor = makeAddr("puls-arc-fork-no");
        treasury = makeAddr("puls-arc-fork-treasury");
        vm.deal(yesBettor, 5 ether);
        vm.deal(noBettor, 5 ether);
        vm.deal(treasury, 0);
        factory = new PulsMarketFactory(USDC, treasury, address(this));
        vm.prank(yesBettor);
        token.approve(address(factory), type(uint256).max);
        vm.prank(noBettor);
        token.approve(address(factory), type(uint256).max);
    }

    function testForkCanonicalMetadataAndNativeBalance() public onFork {
        assertGt(USDC.code.length, 0);
        assertEq(token.decimals(), 6);
        assertFalse(IUSDCBlocklist(USDC).isBlacklisted(yesBettor));
        assertEq(address(factory.usdc()), USDC);
        assertEq(factory.MAX_FEE(), 500);
        assertEq(factory.feeBps(), 200);
        assertEq(yesBettor.balance, 5e18);
        assertEq(token.balanceOf(yesBettor), 5e6);
        // ERC-20 truncation: sub-micro-USDC native gas units are not lost.
        vm.deal(yesBettor, 5e18 + 123);
        assertEq(token.balanceOf(yesBettor), 5e6);
        assertEq(yesBettor.balance, 5e18 + 123);
    }

    function testForkYesOneNoTwoYesWins() public onFork {
        uint256 id = _seedTwoSided();
        vm.warp(block.timestamp + 60);
        factory.resolveMarket(id, true);
        assertEq(factory.previewClaim(id, yesBettor), 2_960_000);
        assertEq(factory.previewClaim(id, noBettor), 0);
        vm.prank(yesBettor);
        assertEq(factory.claim(id), 2_960_000);
        assertEq(token.balanceOf(yesBettor), 6_960_000);
        assertEq(yesBettor.balance, 6_960_000 * 1e12);
        assertEq(factory.withdrawFees(id), 40_000);
        assertEq(token.balanceOf(treasury), 40_000);
        factory.closeClaims(id);
        assertEq(token.balanceOf(address(factory)), 0);
    }

    function testForkYesOneNoTwoNoWins() public onFork {
        uint256 id = _seedTwoSided();
        vm.warp(block.timestamp + 60);
        factory.resolveMarket(id, false);
        assertEq(factory.previewClaim(id, noBettor), 2_980_000);
        vm.prank(noBettor);
        assertEq(factory.claim(id), 2_980_000);
        assertEq(token.balanceOf(noBettor), 5_980_000);
        assertEq(factory.withdrawFees(id), 20_000);
        factory.closeClaims(id);
        assertEq(token.balanceOf(address(factory)), 0);
    }

    function testForkOneSidedLosingSideRefundsWithoutFee() public onFork {
        uint256 id = factory.createMarket("Arc fork one-sided refund", uint64(block.timestamp + 60));
        vm.prank(yesBettor);
        factory.bet(id, true, 1_000_000);
        vm.warp(block.timestamp + 60);
        factory.resolveMarket(id, false);
        factory.pause();
        vm.prank(yesBettor);
        assertEq(factory.claim(id), 1_000_000);
        assertEq(token.balanceOf(yesBettor), 5_000_000);
        assertEq(factory.getMarket(id).feeAmount, 0);
        factory.closeClaims(id);
    }

    function testForkNativeZeroRecipientRejectsValue() public onFork {
        vm.deal(address(this), 1 ether);
        (bool success,) = address(0).call{value: 1}("");
        assertFalse(success, "Arc forbids nonzero native value to zero address");
        assertEq(address(this).balance, 1 ether);
    }

    function _seedTwoSided() internal returns (uint256 id) {
        id = factory.createMarket("Arc fork YES 1 USDC vs NO 2 USDC", uint64(block.timestamp + 60));
        vm.prank(yesBettor);
        factory.bet(id, true, 1_000_000);
        vm.prank(noBettor);
        factory.bet(id, false, 2_000_000);
        assertEq(token.balanceOf(address(factory)), 3_000_000);
        assertEq(address(factory).balance, 3e18);
    }
}
