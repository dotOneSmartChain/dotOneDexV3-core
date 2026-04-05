// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity >=0.5.0;

import './pool/IDotOneSwapV3PoolImmutables.sol';
import './pool/IDotOneSwapV3PoolState.sol';
import './pool/IDotOneSwapV3PoolDerivedState.sol';
import './pool/IDotOneSwapV3PoolActions.sol';
import './pool/IDotOneSwapV3PoolOwnerActions.sol';
import './pool/IDotOneSwapV3PoolEvents.sol';

/// @title The interface for a DotOneSwap V3 Pool
/// @notice A DotOneSwap pool facilitates swapping and automated market making between any two assets that strictly conform
/// to the ERC20 specification
/// @dev The pool interface is broken up into many smaller pieces
interface IDotOneSwapV3Pool is
    IDotOneSwapV3PoolImmutables,
    IDotOneSwapV3PoolState,
    IDotOneSwapV3PoolDerivedState,
    IDotOneSwapV3PoolActions,
    IDotOneSwapV3PoolOwnerActions,
    IDotOneSwapV3PoolEvents
{

}
