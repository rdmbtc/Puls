// SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/// @notice Pari-mutuel records and math. Markets live in factory storage.
/// This library never deploys a market or requires seed liquidity.
library PulsMarket {
    uint256 internal constant BPS = 10_000;

    struct Market {
        string question;
        uint64 deadline;
        uint16 feeBps;
        bool resolved;
        bool outcome;
        bool claimsClosed;
        uint256 poolYes;
        uint256 poolNo;
        uint256 totalClaimed;
        uint256 eligibleClaims;
        uint256 processedClaims;
        uint256 feeAmount;
        bool feeClaimed;
    }

    function oneSided(Market storage market) internal view returns (bool) {
        return market.poolYes == 0 || market.poolNo == 0;
    }

    /// @dev Round losing-pool commission down once. Allocate the net pool with
    /// full-precision mulDiv; claim rounding dust stays in this market.
    function calculateFee(Market storage market, bool outcome) internal view returns (uint256) {
        if (oneSided(market)) return 0;
        uint256 losingPool = outcome ? market.poolNo : market.poolYes;
        return Math.mulDiv(losingPool, market.feeBps, BPS);
    }

    function payout(Market storage market, uint256 yesStake, uint256 noStake) internal view returns (uint256) {
        if (oneSided(market)) return yesStake + noStake;
        uint256 winningStake = market.outcome ? yesStake : noStake;
        uint256 winningPool = market.outcome ? market.poolYes : market.poolNo;
        return Math.mulDiv(winningStake, market.poolYes + market.poolNo - market.feeAmount, winningPool);
    }
}
