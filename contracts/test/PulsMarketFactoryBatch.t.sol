// SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

import {Test} from "forge-std/Test.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {PulsMarketFactory} from "../src/PulsMarketFactory.sol";
import {PariMockUSDC} from "./PulsMarketFactory.t.sol";

contract PulsMarketFactoryBatchTest is Test {
    PulsMarketFactory private factory;
    PariMockUSDC private token;
    address private alice = address(0xA11CE);
    address private bob = address(0xB0B);
    address private resolver = address(0x1234);
    uint64 private deadline;

    event MarketCreated(uint256 indexed marketId, string question, uint64 deadline, uint16 feeBps);

    function setUp() public {
        token = new PariMockUSDC();
        factory = new PulsMarketFactory(address(token), address(0x5678), resolver);
        deadline = uint64(block.timestamp + 1 days);
        token.mint(alice, 1_000_000e6);
        token.mint(bob, 1_000_000e6);
        vm.prank(alice);
        token.approve(address(factory), type(uint256).max);
        vm.prank(bob);
        token.approve(address(factory), type(uint256).max);
    }

    function _batch(uint256 length) private view returns (string[] memory questions, uint64[] memory deadlines) {
        questions = new string[](length);
        deadlines = new uint64[](length);
        for (uint256 i; i < length; ++i) {
            questions[i] = string.concat("Question ", vm.toString(i));
            deadlines[i] = deadline + uint64(i);
        }
    }

    function _bet(uint256 id, bool side, uint256 amount) private {
        vm.prank(side ? alice : bob);
        factory.bet(id, side, amount);
    }

    function _twoSided(uint256 yesAmount, uint256 noAmount) private returns (uint256 id) {
        id = factory.createMarket("Pari-mutuel quote", deadline);
        _bet(id, true, yesAmount);
        _bet(id, false, noAmount);
    }

    function testBatch50ReturnsFirstIdEmitsEachAndNeedsNoFunds() public {
        factory.createMarket("Existing", deadline);
        (string[] memory questions, uint64[] memory deadlines) = _batch(50);
        for (uint256 i; i < 50; ++i) {
            vm.expectEmit(true, false, false, true, address(factory));
            emit MarketCreated(i + 1, questions[i], deadlines[i], 200);
        }
        assertEq(factory.createMarkets(questions, deadlines), 1);
        assertEq(factory.marketCount(), 51);
        assertEq(token.balanceOf(address(factory)), 0);
        for (uint256 i; i < 50; ++i) {
            assertEq(factory.getMarket(i + 1).question, questions[i]);
            assertEq(factory.getMarket(i + 1).deadline, deadlines[i]);
            assertEq(factory.getMarket(i + 1).feeBps, 200);
            assertEq(factory.getMarket(i + 1).poolYes, 0);
            assertEq(factory.getMarket(i + 1).poolNo, 0);
        }
        assertEq(factory.createMarket("After batch", deadline), 51);
    }

    function testRejects51EmptyAndMismatchedLengths() public {
        (string[] memory questions, uint64[] memory deadlines) = _batch(51);
        vm.expectRevert(PulsMarketFactory.InvalidQuestion.selector);
        factory.createMarkets(questions, deadlines);
        (questions, deadlines) = _batch(0);
        vm.expectRevert(PulsMarketFactory.InvalidQuestion.selector);
        factory.createMarkets(questions, deadlines);
        (questions, deadlines) = _batch(2);
        vm.expectRevert(PulsMarketFactory.InvalidQuestion.selector);
        factory.createMarkets(questions, new uint64[](1));
        assertEq(factory.marketCount(), 0);
    }

    function testBatchRevertsAllEarlierWritesForInvalidLastQuestion() public {
        (string[] memory questions, uint64[] memory deadlines) = _batch(50);
        questions[49] = "";
        vm.expectRevert(PulsMarketFactory.InvalidQuestion.selector);
        factory.createMarkets(questions, deadlines);
        assertEq(factory.marketCount(), 0);
        vm.expectRevert(PulsMarketFactory.InvalidMarket.selector);
        factory.getMarket(0);
        assertEq(factory.createMarket("No gap after rollback", deadline), 0);
    }

    function testBatchRevertsAllEarlierWritesForExpiredLastDeadline() public {
        factory.createMarket("Existing survives", deadline);
        (string[] memory questions, uint64[] memory deadlines) = _batch(3);
        deadlines[2] = uint64(block.timestamp);
        vm.expectRevert(PulsMarketFactory.InvalidDeadline.selector);
        factory.createMarkets(questions, deadlines);
        assertEq(factory.marketCount(), 1);
        assertEq(factory.getMarket(0).question, "Existing survives");
        assertEq(factory.createMarket("No gap", deadline), 1);
    }

    function testBatchOwnerAndPauseChecksMatchSingleCreate() public {
        (string[] memory questions, uint64[] memory deadlines) = _batch(1);
        vm.prank(alice);
        vm.expectRevert();
        factory.createMarkets(questions, deadlines);
        factory.pause();
        vm.expectRevert();
        factory.createMarkets(questions, deadlines);
        assertEq(factory.marketCount(), 0);
        factory.unpause();
        assertEq(factory.createMarkets(questions, deadlines), 0);
    }

    function testBatchFeeSnapshotSurvivesGlobalFeeUpdate() public {
        factory.setFee(500);
        (string[] memory questions, uint64[] memory deadlines) = _batch(2);
        factory.createMarkets(questions, deadlines);
        factory.setFee(0);
        _bet(0, true, 1e6);
        _bet(0, false, 2e6);
        assertEq(factory.getMarket(0).feeBps, 500);
        assertEq(factory.getMarket(1).feeBps, 500);
        assertEq(factory.multiplierBps(0, true), 29_000);
        assertEq(factory.multiplierBps(0, false), 14_750);
        assertEq(factory.getMarket(factory.createMarket("New zero fee", deadline)).feeBps, 0);
    }

    function testMultiplierDefaultExamplesUseLosingPoolFee() public {
        uint256 id = _twoSided(1e6, 2e6);
        assertEq(factory.multiplierBps(id, true), 29_600);
        // NO pool=2; its losing YES pool=1, fee=.02, payout=2.98 => x1.49.
        assertEq(factory.multiplierBps(id, false), 14_900);
        factory.setFee(0);
        uint256 noFeeId = _twoSided(1e6, 2e6);
        assertEq(factory.multiplierBps(noFeeId, true), 30_000);
        assertEq(factory.multiplierBps(noFeeId, false), 15_000);
    }

    function testMultiplierHasSameHypotheticalValueBeforeAfterResolutionAndClaim() public {
        uint256 id = _twoSided(1e6, 2e6);
        uint256 yesQuote = factory.multiplierBps(id, true);
        uint256 noQuote = factory.multiplierBps(id, false);
        vm.warp(deadline);
        vm.prank(resolver);
        factory.resolveMarket(id, true);
        assertEq(factory.multiplierBps(id, true), yesQuote);
        assertEq(factory.multiplierBps(id, false), noQuote);
        vm.prank(alice);
        factory.claim(id);
        factory.withdrawFees(id);
        factory.closeClaims(id);
        factory.pause();
        assertEq(factory.multiplierBps(id, true), yesQuote);
        assertEq(factory.multiplierBps(id, false), noQuote);
    }

    function testMultiplierMissingEmptyAndOneSidedAreZero() public {
        assertEq(factory.multiplierBps(0, true), 0);
        assertEq(factory.multiplierBps(type(uint256).max, false), 0);
        uint256 id = factory.createMarket("Empty", deadline);
        assertEq(factory.multiplierBps(id, true), 0);
        assertEq(factory.multiplierBps(id, false), 0);
        _bet(id, true, 1e6);
        assertEq(factory.multiplierBps(id, true), 0);
        assertEq(factory.multiplierBps(id, false), 0);
        vm.warp(deadline);
        vm.prank(resolver);
        factory.resolveMarket(id, false);
        assertEq(factory.multiplierBps(id, true), 0);
        assertEq(factory.multiplierBps(id, false), 0);
        assertEq(factory.previewClaim(id, alice), 1e6);
    }

    function testMultiplierRoundsFeeBeforeRatioExactlyAsPayout() public {
        uint256 id = _twoSided(1, 51);
        assertEq(factory.multiplierBps(id, true), 510_000);
        assertEq(factory.multiplierBps(id, false), 10_196);
        vm.warp(deadline);
        vm.prank(resolver);
        factory.resolveMarket(id, true);
        assertEq(factory.previewClaim(id, alice), 51);
    }

    function testFuzzMultiplierUsesSnapshotAndConservativeBpsRounding(uint96 yesRaw, uint96 noRaw, uint16 feeRaw)
        public
    {
        uint256 yesAmount = bound(uint256(yesRaw), 1, 1_000_000e6);
        uint256 noAmount = bound(uint256(noRaw), 1, 1_000_000e6);
        uint16 snapshot = uint16(bound(feeRaw, 0, 500));
        factory.setFee(snapshot);
        uint256 id = _twoSided(yesAmount, noAmount);
        factory.setFee(snapshot == 0 ? 500 : 0);
        uint256 yesNet = yesAmount + noAmount - noAmount * snapshot / 10_000;
        uint256 noNet = yesAmount + noAmount - yesAmount * snapshot / 10_000;
        uint256 yesQuote = factory.multiplierBps(id, true);
        uint256 noQuote = factory.multiplierBps(id, false);
        assertEq(yesQuote, Math.mulDiv(10_000, yesNet, yesAmount));
        assertEq(noQuote, Math.mulDiv(10_000, noNet, noAmount));
        // An integer bps quote rounds down; its implied whole-pool payout never
        // exceeds the exact payout, and the discarded ratio is below one bp.
        assertLe(yesQuote * yesAmount, yesNet * 10_000);
        assertLt(yesNet * 10_000 - yesQuote * yesAmount, yesAmount);
        assertLe(noQuote * noAmount, noNet * 10_000);
        assertLt(noNet * 10_000 - noQuote * noAmount, noAmount);
    }
}
