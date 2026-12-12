// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {PulsMarketFactory} from "../src/PulsMarketFactory.sol";

interface IPariTokenReceiver {
    function onTokenTransfer() external;
}

/// @dev A six-decimal token with Arc's blacklist query and adversarial transfer modes.
contract PariMockUSDC {
    uint8 public decimals = 6;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => bool) public isBlacklisted;
    bool public failTransfers;
    bool public noReturnData;
    bool public callback;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function setDecimals(uint8 value) external {
        decimals = value;
    }

    function setBlacklisted(address account, bool value) external {
        isBlacklisted[account] = value;
    }

    function setFailTransfers(bool value) external {
        failTransfers = value;
    }

    function setNoReturnData(bool value) external {
        noReturnData = value;
    }

    function setCallback(bool value) external {
        callback = value;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        if (failTransfers) return false;
        _transfer(msg.sender, to, amount);
        if (callback && to.code.length > 0) IPariTokenReceiver(to).onTokenTransfer();
        if (noReturnData) {
            assembly ("memory-safe") { return(0, 0) }
        }
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        if (failTransfers) return false;
        uint256 approved = allowance[from][msg.sender];
        require(approved >= amount, "allowance");
        if (approved != type(uint256).max) allowance[from][msg.sender] = approved - amount;
        _transfer(from, to, amount);
        if (noReturnData) {
            assembly ("memory-safe") { return(0, 0) }
        }
        return true;
    }

    function _transfer(address from, address to, uint256 amount) internal {
        require(to != address(0), "zero recipient");
        require(!isBlacklisted[from] && !isBlacklisted[to], "blacklisted");
        require(balanceOf[from] >= amount, "balance");
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
    }
}

contract PariReenteringWinner is IPariTokenReceiver {
    PulsMarketFactory public factory;
    PariMockUSDC public token;
    uint256 public reentryMarket;
    bool public attempted;
    bool public succeeded;

    constructor(PulsMarketFactory target, PariMockUSDC usdc) {
        factory = target;
        token = usdc;
        usdc.approve(address(target), type(uint256).max);
    }

    function bet(uint256 id, bool side, uint256 amount) external {
        factory.bet(id, side, amount);
    }

    function claim(uint256 id, uint256 otherId) external {
        reentryMarket = otherId;
        factory.claim(id);
    }

    function onTokenTransfer() external {
        require(msg.sender == address(token));
        attempted = true;
        (succeeded,) = address(factory).call(abi.encodeWithSelector(factory.claim.selector, reentryMarket));
    }
}

contract PulsMarketFactoryTest is Test {
    PariMockUSDC internal token;
    PulsMarketFactory internal factory;
    address internal alice = address(0xA11CE);
    address internal bob = address(0xB0B);
    address internal carol = address(0xCA201);
    address internal resolver = address(0x1234);
    address internal treasury = address(0x5678);
    uint64 internal deadline;

    function setUp() public {
        token = new PariMockUSDC();
        factory = new PulsMarketFactory(address(token), treasury, resolver);
        deadline = uint64(block.timestamp + 1 days);
        _fundAndApprove(alice, 1_000_000e6);
        _fundAndApprove(bob, 1_000_000e6);
        _fundAndApprove(carol, 1_000_000e6);
    }

    function _fundAndApprove(address account, uint256 amount) internal {
        token.mint(account, amount);
        vm.prank(account);
        token.approve(address(factory), type(uint256).max);
    }

    function _create() internal returns (uint256) {
        return factory.createMarket("BTC above 100k at deadline?", deadline);
    }

    function _bet(uint256 id, address account, bool side, uint256 amount) internal {
        vm.prank(account);
        factory.bet(id, side, amount);
    }

    function _resolve(uint256 id, bool outcome) internal {
        vm.warp(deadline);
        vm.prank(resolver);
        factory.resolveMarket(id, outcome);
    }

    function _claim(uint256 id, address account) internal returns (uint256) {
        uint256 beforeBalance = token.balanceOf(account);
        vm.prank(account);
        factory.claim(id);
        return token.balanceOf(account) - beforeBalance;
    }

    function testCreationNeedsNoLiquidityAndUsesSequentialIds() public {
        uint256 ownerBalance = token.balanceOf(address(this));
        assertEq(_create(), 0);
        assertEq(_create(), 1);
        assertEq(factory.marketCount(), 2);
        assertEq(token.balanceOf(address(this)), ownerBalance);
        assertEq(token.balanceOf(address(factory)), 0);
        assertEq(factory.MAX_FEE(), 500);
        assertEq(factory.feeBps(), 200);
    }

    function testDefaultYesPayoutAndFeeAreExactlyFunded() public {
        uint256 id = _create();
        _bet(id, alice, true, 1e6);
        _bet(id, bob, false, 2e6);
        _resolve(id, true);
        assertEq(factory.previewClaim(id, alice), 2_960_000);
        assertEq(_claim(id, alice), 2_960_000);
        assertTrue(factory.claimed(id, alice));
        factory.withdrawFees(id);
        assertEq(token.balanceOf(treasury), 40_000);
        assertEq(token.balanceOf(address(factory)), 0);
    }

    function testDefaultNoPayoutChargesOnlyLosingPool() public {
        uint256 id = _create();
        _bet(id, alice, true, 1e6);
        _bet(id, bob, false, 2e6);
        _resolve(id, false);
        assertEq(_claim(id, bob), 2_980_000);
        factory.withdrawFees(id);
        assertEq(token.balanceOf(treasury), 20_000);
        assertEq(token.balanceOf(address(factory)), 0);
    }

    function testZeroFeeExamplesMatchThreeAndOnePointFiveMultipliers() public {
        factory.setFee(0);
        uint256 yesId = _create();
        uint256 noId = _create();
        _bet(yesId, alice, true, 1e6);
        _bet(yesId, bob, false, 2e6);
        _bet(noId, alice, true, 1e6);
        _bet(noId, bob, false, 2e6);
        _resolve(yesId, true);
        _resolve(noId, false);
        assertEq(_claim(yesId, alice), 3e6);
        assertEq(_claim(noId, bob), 3e6);
    }

    function testFeeSnapshotCannotBeChangedAfterParticipantsBet() public {
        uint256 oldId = _create();
        _bet(oldId, alice, true, 1e6);
        _bet(oldId, bob, false, 2e6);
        factory.setFee(500);
        uint256 newId = _create();
        _bet(newId, alice, true, 1e6);
        _bet(newId, bob, false, 2e6);
        _resolve(oldId, true);
        _resolve(newId, true);
        assertEq(_claim(oldId, alice), 2_960_000);
        assertEq(_claim(newId, alice), 2_900_000);
    }

    function testFeeWithdrawalCannotSpendUnclaimedPayoutsOrWithdrawTwice() public {
        uint256 id = _create();
        _bet(id, alice, true, 1e6);
        _bet(id, bob, false, 2e6);
        _resolve(id, true);
        factory.withdrawFees(id);
        assertEq(token.balanceOf(treasury), 40_000);
        assertEq(token.balanceOf(address(factory)), 2_960_000);
        try factory.withdrawFees(id) {} catch {}
        assertEq(token.balanceOf(treasury), 40_000);
        assertEq(_claim(id, alice), 2_960_000);
    }

    function testBlockedTreasuryDoesNotPreventResolutionOrWinnerClaim() public {
        uint256 id = _create();
        _bet(id, alice, true, 1e6);
        _bet(id, bob, false, 2e6);
        token.setBlacklisted(treasury, true);
        _resolve(id, true);
        assertEq(_claim(id, alice), 2_960_000);
        vm.expectRevert();
        factory.withdrawFees(id);
        token.setBlacklisted(treasury, false);
        factory.withdrawFees(id);
        assertEq(token.balanceOf(treasury), 40_000);
    }

    function testOneSidedPoolRefundsWithoutFeeForEitherOutcome() public {
        uint256 winId = _create();
        uint256 loseId = _create();
        _bet(winId, alice, true, 1e6);
        _bet(winId, bob, true, 2e6);
        _bet(loseId, alice, true, 1e6);
        _bet(loseId, bob, true, 2e6);
        _resolve(winId, true);
        _resolve(loseId, false);
        assertEq(_claim(winId, alice), 1e6);
        assertEq(_claim(winId, bob), 2e6);
        assertEq(_claim(loseId, alice), 1e6);
        assertEq(_claim(loseId, bob), 2e6);
        assertEq(token.balanceOf(treasury), 0);
        assertEq(token.balanceOf(address(factory)), 0);
    }

    function testEmptyMarketResolvesAndClosesWithoutDivisionByZero() public {
        uint256 id = _create();
        _resolve(id, true);
        assertEq(factory.previewClaim(id, alice), 0);
        factory.closeClaims(id);
        assertEq(token.balanceOf(address(factory)), 0);
    }

    function testFuzzOneSidedPoolAlwaysRefunds(bool side, bool outcome, uint96 rawAmount) public {
        uint256 amount = bound(rawAmount, 1, 1_000_000e6);
        uint256 id = _create();
        _bet(id, alice, side, amount);
        _resolve(id, outcome);
        assertEq(_claim(id, alice), amount);
        factory.closeClaims(id);
        assertEq(token.balanceOf(treasury), 0);
        assertEq(token.balanceOf(address(factory)), 0);
    }

    function testDonationDoesNotChangePayoutAndCannotDrainAnotherMarket() public {
        uint256 id = _create();
        uint256 other = _create();
        _bet(id, alice, true, 1e6);
        _bet(id, bob, false, 2e6);
        _bet(other, carol, true, 7e6);
        token.mint(address(factory), 9e6);
        _resolve(id, true);
        assertEq(_claim(id, alice), 2_960_000);
        factory.withdrawFees(id);
        factory.closeClaims(id);
        // A sweep of one market must never use the global token balance.
        uint256 treasuryBefore = token.balanceOf(treasury);
        try factory.sweepDust(id) {} catch {}
        assertEq(token.balanceOf(treasury), treasuryBefore);
        _resolve(other, false);
        assertEq(_claim(other, carol), 7e6);
        assertEq(token.balanceOf(address(factory)), 9e6);
    }

    function testRoundingDustCanOnlyBeSweptAfterAllEligibleClaims() public {
        factory.setFee(0);
        uint256 id = _create();
        _bet(id, alice, true, 1);
        _bet(id, carol, true, 2);
        _bet(id, bob, false, 1);
        _resolve(id, true);
        vm.expectRevert();
        factory.sweepDust(id);
        vm.expectRevert();
        factory.closeClaims(id);
        assertEq(_claim(id, alice), 1);
        vm.expectRevert();
        factory.closeClaims(id);
        assertEq(_claim(id, carol), 2);
        factory.closeClaims(id);
        factory.sweepDust(id);
        assertEq(token.balanceOf(treasury), 1);
        assertEq(token.balanceOf(address(factory)), 0);
        vm.expectRevert();
        vm.prank(alice);
        factory.claim(id);
    }

    function testUserOnBothSidesCanClaimWinningStakeOnce() public {
        uint256 id = _create();
        _bet(id, alice, true, 1e6);
        _bet(id, alice, false, 2e6);
        _bet(id, bob, true, 1e6);
        _resolve(id, true);
        assertEq(_claim(id, alice), 1_980_000);
        vm.expectRevert();
        vm.prank(alice);
        factory.claim(id);
        assertEq(_claim(id, bob), 1_980_000);
        factory.closeClaims(id);
    }

    function testRepeatedBetsDoNotCreateUnclaimableEligibleClaims() public {
        uint256 id = _create();
        _bet(id, alice, true, 1e6);
        _bet(id, alice, true, 2e6);
        _bet(id, alice, false, 1e6);
        _bet(id, alice, false, 1e6);
        _resolve(id, true);
        assertEq(_claim(id, alice), 4_960_000);
        factory.closeClaims(id);
    }

    function testRejectsZeroLateAndPostResolutionBets() public {
        uint256 id = _create();
        vm.expectRevert();
        _bet(id, alice, true, 0);
        vm.warp(deadline);
        vm.expectRevert();
        _bet(id, alice, true, 1e6);
        vm.prank(resolver);
        factory.resolveMarket(id, true);
        vm.expectRevert();
        _bet(id, alice, true, 1e6);
    }

    function testRejectsEarlyDoubleAndUnauthorizedResolution() public {
        uint256 id = _create();
        vm.expectRevert();
        vm.prank(resolver);
        factory.resolveMarket(id, true);
        vm.warp(deadline);
        vm.expectRevert();
        factory.resolveMarket(id, true); // Owner is deliberately not resolver.
        vm.prank(resolver);
        factory.resolveMarket(id, true);
        vm.expectRevert();
        vm.prank(resolver);
        factory.resolveMarket(id, false);
    }

    function testRejectsUnknownMarketAcrossMoneyMutations() public {
        vm.expectRevert();
        _bet(0, alice, true, 1);
        vm.expectRevert();
        vm.prank(resolver);
        factory.resolveMarket(0, true);
        vm.expectRevert();
        vm.prank(alice);
        factory.claim(0);
        vm.expectRevert();
        factory.closeClaims(0);
        vm.expectRevert();
        factory.sweepDust(0);
    }

    function testPauseStopsBetsAndResolutionButNeverClaims() public {
        uint256 resolvedId = _create();
        uint256 openId = _create();
        _bet(resolvedId, alice, true, 1e6);
        _resolve(resolvedId, true);
        factory.pause();
        vm.expectRevert();
        _bet(openId, bob, false, 1e6);
        vm.expectRevert();
        vm.prank(resolver);
        factory.resolveMarket(openId, true);
        assertEq(_claim(resolvedId, alice), 1e6);
        factory.unpause();
        vm.prank(resolver);
        factory.resolveMarket(openId, true);
    }

    function testOnlyOwnerCanConfigureAndFeeCannotExceedFivePercent() public {
        vm.expectRevert();
        factory.setFee(501);
        vm.expectRevert();
        vm.prank(alice);
        factory.setFee(100);
        vm.expectRevert();
        vm.prank(alice);
        factory.setResolver(alice);
        vm.expectRevert();
        vm.prank(alice);
        factory.pause();
        vm.expectRevert();
        vm.prank(alice);
        _create();
        factory.setResolver(alice);
        uint256 id = _create();
        vm.warp(deadline);
        vm.prank(alice);
        factory.resolveMarket(id, true);
    }

    function testOwnershipUsesTwoSteps() public {
        factory.transferOwnership(alice);
        assertEq(factory.owner(), address(this));
        vm.expectRevert();
        vm.prank(bob);
        factory.acceptOwnership();
        vm.prank(alice);
        factory.acceptOwnership();
        assertEq(factory.owner(), alice);
    }

    function testRejectedTransferDoesNotBurnClaimOrIncreaseStake() public {
        uint256 id = _create();
        token.setFailTransfers(true);
        vm.expectRevert();
        _bet(id, alice, true, 1e6);
        token.setFailTransfers(false);
        _bet(id, alice, true, 1e6);
        _resolve(id, false);
        token.setFailTransfers(true);
        vm.expectRevert();
        vm.prank(alice);
        factory.claim(id);
        assertFalse(factory.claimed(id, alice));
        token.setFailTransfers(false);
        assertEq(_claim(id, alice), 1e6);
        assertEq(token.balanceOf(address(factory)), 0);
    }

    function testSafeERC20AcceptsTokenWithNoReturnData() public {
        uint256 id = _create();
        token.setNoReturnData(true);
        _bet(id, alice, true, 1e6);
        _resolve(id, false);
        assertEq(_claim(id, alice), 1e6);
    }

    function testBlockedRecipientCannotLoseClaimAndCanRetryWhenUnblocked() public {
        uint256 id = _create();
        _bet(id, alice, true, 1e6);
        _resolve(id, true);
        token.setBlacklisted(alice, true);
        vm.expectRevert();
        vm.prank(alice);
        factory.claim(id);
        assertFalse(factory.claimed(id, alice));
        token.setBlacklisted(alice, false);
        assertEq(_claim(id, alice), 1e6);
    }

    function testRejectsZeroAndBlockedTreasuryBeforeDeployment() public {
        vm.expectRevert();
        new PulsMarketFactory(address(token), address(0), resolver);
        token.setBlacklisted(treasury, true);
        vm.expectRevert();
        new PulsMarketFactory(address(token), treasury, resolver);
        vm.expectRevert();
        factory.setResolver(address(0));
        vm.expectRevert();
        factory.transferOwnership(address(0));
    }

    function testRejectsNative18DecimalTokenAsCollateral() public {
        token.setDecimals(18);
        vm.expectRevert();
        new PulsMarketFactory(address(token), treasury, resolver);
    }

    function testReentrantCrossMarketClaimIsRejected() public {
        uint256 first = _create();
        uint256 second = _create();
        PariReenteringWinner actor = new PariReenteringWinner(factory, token);
        token.mint(address(actor), 2e6);
        actor.bet(first, true, 1e6);
        actor.bet(second, true, 1e6);
        _resolve(first, true);
        _resolve(second, true);
        token.setCallback(true);
        actor.claim(first, second);
        assertTrue(actor.attempted());
        assertFalse(actor.succeeded());
        assertTrue(factory.claimed(first, address(actor)));
        assertFalse(factory.claimed(second, address(actor)));
        assertEq(token.balanceOf(address(actor)), 1e6);
        token.setCallback(false);
        actor.claim(second, first);
        assertEq(token.balanceOf(address(actor)), 2e6);
    }

    function testFuzzPayoutsNeverExceedRecordedPools(uint96 a, uint96 b, uint96 c, bool outcome) public {
        uint256 yesA = bound(a, 1, 1_000_000e6);
        uint256 yesC = bound(c, 1, 1_000_000e6);
        uint256 noB = bound(b, 1, 1_000_000e6);
        uint256 id = _create();
        _bet(id, alice, true, yesA);
        _bet(id, carol, true, yesC);
        _bet(id, bob, false, noB);
        _resolve(id, outcome);
        uint256 paid;
        if (outcome) {
            paid = _claim(id, alice) + _claim(id, carol);
        } else {
            paid = _claim(id, bob);
        }
        uint256 expectedFee = (outcome ? noB : yesA + yesC) * 200 / 10_000;
        if (expectedFee > 0) factory.withdrawFees(id);
        uint256 pool = yesA + yesC + noB;
        assertLe(paid + token.balanceOf(treasury), pool);
        factory.closeClaims(id);
        uint256 dust = token.balanceOf(address(factory));
        if (dust > 0) factory.sweepDust(id);
        assertEq(paid + token.balanceOf(treasury), pool);
        assertEq(token.balanceOf(address(factory)), 0);
    }

    function testFullPrecisionPayoutHandlesProductAboveUint256() public {
        factory.setFee(0);
        uint256 id = _create();
        uint256 unit = uint256(1) << 200;
        token.mint(alice, unit);
        token.mint(carol, unit);
        token.mint(bob, unit * 2);
        _bet(id, alice, true, unit);
        _bet(id, carol, true, unit);
        _bet(id, bob, false, unit * 2);
        _resolve(id, true);
        assertEq(_claim(id, alice), unit * 2);
        assertEq(_claim(id, carol), unit * 2);
        factory.closeClaims(id);
        assertEq(token.balanceOf(address(factory)), 0);
    }
}
