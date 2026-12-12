// SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {PulsMarket} from "./PulsMarket.sol";

interface IUSDCBlocklist {
    function isBlacklisted(address account) external view returns (bool);
}

/// @title PULS participant-funded pari-mutuel markets
/// @notice Arc ERC-20 USDC uses 6 decimals. Native gas USDC uses 18 decimals.
/// Markets have independent pool counters and fee snapshots. No seed liquidity,
/// token minting, AMM, per-market deployment, or arbitrary principal withdrawal.
contract PulsMarketFactory is Ownable2Step, Pausable, ReentrancyGuard {
    using SafeERC20 for IERC20;
    using PulsMarket for PulsMarket.Market;

    IERC20 public immutable usdc;
    uint256 public immutable MAX_FEE;
    uint16 public constant DEFAULT_FEE = 200;
    uint8 public constant USDC_DECIMALS = 6;
    address public immutable treasury;
    address public resolver;
    uint16 public feeBps = DEFAULT_FEE;
    uint256 public marketCount;

    mapping(uint256 => PulsMarket.Market) private _markets;
    mapping(uint256 => mapping(address => uint256)) public stakesYes;
    mapping(uint256 => mapping(address => uint256)) public stakesNo;
    mapping(uint256 => mapping(address => bool)) public claimed;
    mapping(uint256 => uint256) public bettorCountYes;
    mapping(uint256 => uint256) public bettorCountNo;

    event MarketCreated(uint256 indexed marketId, string question, uint64 deadline, uint16 feeBps);
    event Bet(uint256 indexed marketId, address indexed user, bool side, uint256 amount);
    event Resolved(uint256 indexed marketId, bool outcome, uint256 feeAmount, bool refund);
    event Claimed(uint256 indexed marketId, address indexed user, uint256 payout);
    event FeeUpdated(uint16 previousFee, uint16 newFee);
    event ResolverUpdated(address indexed previousResolver, address indexed newResolver);
    event ClaimsClosed(uint256 indexed marketId);
    event DustSwept(uint256 indexed marketId, address indexed treasury, uint256 amount);
    event FeesWithdrawn(uint256 indexed marketId, address indexed treasury, uint256 amount);

    error InvalidAddress();
    error BlockedAddress(address account);
    error BlocklistUnavailable();
    error InvalidUSDC();
    error InvalidMarket();
    error InvalidQuestion();
    error InvalidDeadline();
    error ZeroAmount();
    error MarketClosed();
    error AlreadyResolved();
    error NotResolved();
    error NotResolver();
    error AlreadyClaimed();
    error NoPosition();
    error ClaimsStillOpen();
    error ClaimsAlreadyClosed();
    error FeeTooHigh();
    error FeesAlreadyWithdrawn();
    error UnexpectedTransferAmount();

    modifier onlyResolver() {
        if (msg.sender != resolver) revert NotResolver();
        _;
    }

    constructor(address usdc_, address treasury_, address resolver_) Ownable(msg.sender) {
        if (usdc_ == address(0) || usdc_.code.length == 0) revert InvalidUSDC();
        if (IERC20Metadata(usdc_).decimals() != USDC_DECIMALS) revert InvalidUSDC();
        usdc = IERC20(usdc_);
        MAX_FEE = 500;
        _requireAllowed(treasury_);
        _requireAllowed(resolver_);
        _requireAllowed(address(this));
        treasury = treasury_;
        resolver = resolver_;
        emit ResolverUpdated(address(0), resolver_);
    }

    function createMarket(string calldata question, uint64 deadline)
        external
        onlyOwner
        whenNotPaused
        returns (uint256 marketId)
    {
        return _create(question, deadline);
    }

    /// @notice Create up to 50 records atomically without deploying contracts.
    function createMarkets(string[] calldata questions, uint64[] calldata deadlines)
        external
        onlyOwner
        whenNotPaused
        returns (uint256 firstMarketId)
    {
        uint256 length = questions.length;
        if (length == 0 || length > 50 || length != deadlines.length) revert InvalidQuestion();
        firstMarketId = marketCount;
        for (uint256 i; i < length; ++i) {
            _create(questions[i], deadlines[i]);
        }
    }

    function _create(string calldata question, uint64 deadline) private returns (uint256 marketId) {
        if (bytes(question).length == 0 || bytes(question).length > 512) revert InvalidQuestion();
        if (deadline <= block.timestamp) revert InvalidDeadline();
        marketId = marketCount++;
        PulsMarket.Market storage market = _markets[marketId];
        market.question = question;
        market.deadline = deadline;
        market.feeBps = feeBps;
        emit MarketCreated(marketId, question, deadline, feeBps);
    }

    /// @notice Current hypothetical payout per unit stake in basis points.
    /// Zero means no two-sided quote. Fees use this market's snapshot and are
    /// rounded exactly as settlement does, including after resolution.
    function multiplierBps(uint256 marketId, bool side) external view returns (uint256) {
        if (marketId >= marketCount) return 0;
        PulsMarket.Market storage market = _markets[marketId];
        if (market.oneSided()) return 0;
        uint256 sidePool = side ? market.poolYes : market.poolNo;
        return Math.mulDiv(10_000, market.poolYes + market.poolNo - market.calculateFee(side), sidePool);
    }

    function bet(uint256 marketId, bool side, uint256 amount) external whenNotPaused nonReentrant {
        PulsMarket.Market storage market = _market(marketId);
        if (market.resolved) revert AlreadyResolved();
        if (block.timestamp >= market.deadline) revert MarketClosed();
        if (amount == 0) revert ZeroAmount();
        _requireAllowed(msg.sender);
        _requireAllowed(address(this));
        // Effects before interaction. The guard also covers tokens with callbacks.
        if (side) {
            if (stakesYes[marketId][msg.sender] == 0) ++bettorCountYes[marketId];
            stakesYes[marketId][msg.sender] += amount;
            market.poolYes += amount;
        } else {
            if (stakesNo[marketId][msg.sender] == 0) ++bettorCountNo[marketId];
            stakesNo[marketId][msg.sender] += amount;
            market.poolNo += amount;
        }
        uint256 beforeBalance = usdc.balanceOf(address(this));
        usdc.safeTransferFrom(msg.sender, address(this), amount);
        if (usdc.balanceOf(address(this)) - beforeBalance != amount) revert UnexpectedTransferAmount();
        emit Bet(marketId, msg.sender, side, amount);
    }

    function resolveMarket(uint256 marketId, bool outcome) external onlyResolver whenNotPaused {
        PulsMarket.Market storage market = _market(marketId);
        if (market.resolved) revert AlreadyResolved();
        if (block.timestamp < market.deadline) revert InvalidDeadline();
        market.resolved = true;
        market.outcome = outcome;
        bool refund = market.oneSided();
        market.feeAmount = market.calculateFee(outcome);
        market.eligibleClaims = refund
            ? bettorCountYes[marketId] + bettorCountNo[marketId]
            : (outcome ? bettorCountYes[marketId] : bettorCountNo[marketId]);
        emit Resolved(marketId, outcome, market.feeAmount, refund);
    }

    /// @notice Claims remain available while paused. No admin can close a market
    /// with an unpaid eligible participant; there is no expiring claim deadline.
    function claim(uint256 marketId) external nonReentrant returns (uint256 amount) {
        PulsMarket.Market storage market = _market(marketId);
        if (!market.resolved) revert NotResolved();
        if (claimed[marketId][msg.sender]) revert AlreadyClaimed();
        if (market.claimsClosed) revert ClaimsAlreadyClosed();
        amount = market.payout(stakesYes[marketId][msg.sender], stakesNo[marketId][msg.sender]);
        if (amount == 0) revert NoPosition();
        _requireAllowed(msg.sender);
        _requireAllowed(address(this));
        claimed[marketId][msg.sender] = true;
        ++market.processedClaims;
        market.totalClaimed += amount;
        usdc.safeTransfer(msg.sender, amount);
        emit Claimed(marketId, msg.sender, amount);
    }

    function previewClaim(uint256 marketId, address user) external view returns (uint256) {
        PulsMarket.Market storage market = _market(marketId);
        if (!market.resolved || market.claimsClosed || claimed[marketId][user]) return 0;
        return market.payout(stakesYes[marketId][user], stakesNo[marketId][user]);
    }

    function closeClaims(uint256 marketId) external {
        PulsMarket.Market storage market = _market(marketId);
        if (!market.resolved) revert NotResolved();
        if (market.claimsClosed) revert ClaimsAlreadyClosed();
        if (market.processedClaims != market.eligibleClaims) revert ClaimsStillOpen();
        market.claimsClosed = true;
        emit ClaimsClosed(marketId);
    }

    /// @notice Sweep only this market's rounding dust after all eligible claims.
    /// Donations are deliberately excluded from both payouts and sweep amounts.
    function sweepDust(uint256 marketId) external onlyOwner nonReentrant returns (uint256 amount) {
        PulsMarket.Market storage market = _market(marketId);
        if (!market.resolved) revert NotResolved();
        if (!market.claimsClosed) revert ClaimsStillOpen();
        amount = market.poolYes + market.poolNo - market.totalClaimed - market.feeAmount;
        if (amount == 0) revert ZeroAmount();
        _requireAllowed(treasury);
        _requireAllowed(address(this));
        market.totalClaimed += amount;
        usdc.safeTransfer(treasury, amount);
        emit DustSwept(marketId, treasury, amount);
    }

    function withdrawFees(uint256 marketId) external onlyOwner nonReentrant returns (uint256 amount) {
        PulsMarket.Market storage market = _market(marketId);
        if (!market.resolved) revert NotResolved();
        if (market.feeClaimed) revert FeesAlreadyWithdrawn();
        amount = market.feeAmount;
        if (amount == 0) revert ZeroAmount();
        _requireAllowed(treasury);
        _requireAllowed(address(this));
        market.feeClaimed = true;
        usdc.safeTransfer(treasury, amount);
        emit FeesWithdrawn(marketId, treasury, amount);
    }

    /// @notice Applies to future markets only; existing stakes keep their fee.
    function setFee(uint16 newFee) external onlyOwner {
        if (newFee > MAX_FEE) revert FeeTooHigh();
        emit FeeUpdated(feeBps, newFee);
        feeBps = newFee;
    }

    function setResolver(address newResolver) external onlyOwner {
        _requireAllowed(newResolver);
        emit ResolverUpdated(resolver, newResolver);
        resolver = newResolver;
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    function transferOwnership(address newOwner) public override onlyOwner {
        _requireAllowed(newOwner);
        super.transferOwnership(newOwner);
    }

    function acceptOwnership() public override {
        _requireAllowed(msg.sender);
        super.acceptOwnership();
    }

    /// @dev Keep administrative recovery possible; ownership cannot be burned.
    function renounceOwnership() public view override onlyOwner {
        revert InvalidAddress();
    }

    function getMarket(uint256 marketId) external view returns (PulsMarket.Market memory) {
        return _market(marketId);
    }

    function markets(uint256 marketId) external view returns (PulsMarket.Market memory) {
        return _market(marketId);
    }

    function _market(uint256 marketId) private view returns (PulsMarket.Market storage market) {
        if (marketId >= marketCount) revert InvalidMarket();
        return _markets[marketId];
    }

    /// @dev Fail closed on missing blocklist support; preflight must verify that
    /// Arc's canonical USDC exposes this query before spending deployment gas.
    function _requireAllowed(address account) private view {
        if (account == address(0)) revert InvalidAddress();
        try IUSDCBlocklist(address(usdc)).isBlacklisted(account) returns (bool blocked) {
            if (blocked) revert BlockedAddress(account);
        } catch {
            revert BlocklistUnavailable();
        }
    }
}
