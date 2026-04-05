// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

// ==========================================
// 1. Minimal Mock ERC20 (No imports needed)
// ==========================================
contract MockERC20 {
    string public name;
    string public symbol;
    uint8 public decimals = 18;
    uint256 public totalSupply;
    
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    constructor(string memory _name, string memory _symbol) {
        name = _name;
        symbol = _symbol;
    }

    function mint(address to, uint256 amount) public {
        balanceOf[to] += amount;
        totalSupply += amount;
    }

    function approve(address spender, uint256 amount) public returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function transfer(address to, uint256 amount) public returns (bool) {
        return transferFrom(msg.sender, to, amount);
    }

    function transferFrom(address from, address to, uint256 amount) public returns (bool) {
        require(allowance[from][msg.sender] >= amount || from == msg.sender, "Allowance exceeded");
        require(balanceOf[from] >= amount, "Insufficient balance");
        
        if (from != msg.sender) {
            allowance[from][msg.sender] -= amount;
        }
        
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

// ==========================================
// 2. Interfaces for YOUR 0.7.6 Contracts
// ==========================================
interface IDotOneSwapV3Factory {
    function createPool(address tokenA, address tokenB, uint24 fee) external returns (address pool);
}

interface IDotOneSwapV3Pool {
    function initialize(uint160 sqrtPriceX96) external;
    function mint(address recipient, int24 tickLower, int24 tickUpper, uint128 amount, bytes calldata data) external returns (uint256 amount0, uint256 amount1);
    function swap(address recipient, bool zeroForOne, int256 amountSpecified, uint160 sqrtPriceLimitX96, bytes calldata data) external returns (int256 amount0, int256 amount1);
    function burn(int24 tickLower, int24 tickUpper, uint128 amount) external returns (uint256 amount0, uint256 amount1);
    
    function collect(
        address recipient,
        int24 tickLower,
        int24 tickUpper,
        uint128 amount0Requested,
        uint128 amount1Requested
    ) external returns (uint128 amount0, uint128 amount1);

    function token0() external view returns (address);
    function token1() external view returns (address);
}

// ==========================================
// 3. The Test Contract
// ==========================================
contract LocalVersionTest is Test {
    IDotOneSwapV3Factory factory;
    IDotOneSwapV3Pool pool;
    
    MockERC20 token0;
    MockERC20 token1;

    // Define constants at top of contract or inside function
    uint160 constant MIN_SQRT_RATIO = 4295128739 + 1;
    uint160 constant MAX_SQRT_RATIO = 1461446703485210103287273052203988822378723970342 - 1;

    function sortTokens(address a, address b) internal pure returns (address, address) {
        return a < b ? (a, b) : (b, a);
    }

    function setUp() public {
        // --- DEPLOY FACTORY ---
        // This looks for "DotOneSwapV3Factory.sol" in your src/ folder. 
        // Ensure the name matches YOUR file name exactly.
        bytes memory factoryBytecode = vm.getCode("DotOneSwapV3Factory.sol:DotOneSwapV3Factory");
        address factoryAddress;
        
        // Deploy using assembly to handle the bytecode directly
        assembly {
            factoryAddress := create(0, add(factoryBytecode, 0x20), mload(factoryBytecode))
        }
        require(factoryAddress != address(0), "Factory deployment failed");
        factory = IDotOneSwapV3Factory(factoryAddress);

        // --- DEPLOY TOKENS ---
        MockERC20 tA = new MockERC20("Token A", "TKNA");
        MockERC20 tB = new MockERC20("Token B", "TKNB");
        
        // Sort them so we know which is token0 and token1
        (address t0, address t1) = sortTokens(address(tA), address(tB));
        token0 = MockERC20(t0);
        token1 = MockERC20(t1);

        // --- CREATE POOL ---
        address poolAddress = factory.createPool(address(token0), address(token1), 3000);
        require(poolAddress != address(0), "Pool creation failed");
        pool = IDotOneSwapV3Pool(poolAddress);
        
        // --- INITIALIZE POOL ---
        // Initialize price to 1:1
        pool.initialize(79228162514264337593543950336);
    }

    function test_LocalMintAndSwap() public {
        uint256 amount = 1000 ether;

        // 1. Mint tokens to ourselves
        token0.mint(address(this), amount);
        token1.mint(address(this), amount);

        // 2. Approve the pool
        token0.approve(address(pool), amount);
        token1.approve(address(pool), amount);

        // 3. Add Liquidity
        // The pool will call `DotOneSwapV3MintCallback` below
        pool.mint(address(this), -60, 60, 1 ether, "");
        
        console.log("Liquidity added successfully!");

        // 4. Perform a Swap
        // Mint extra token1 to buy token0
        token1.mint(address(this), 10 ether);
        token1.approve(address(pool), 10 ether);

        // Swap Token1 -> Token0
        pool.swap(
            address(this), 
            false, // zeroForOne = false (We are selling Token1)
            1 ether, 
            MAX_SQRT_RATIO, // SqrtPriceLimit
            ""
        );
        
        console.log("Swap executed successfully!");
        console.log("Token0 Balance:", token0.balanceOf(address(this)));
    }


    function test_LocalBurnAndCollect() public {
        // ==========================================
        // 1. SETUP: Mint Liquidity First
        // ==========================================
        uint256 amountToMint = 1000 ether;
        token0.mint(address(this), amountToMint);
        token1.mint(address(this), amountToMint);
        token0.approve(address(pool), amountToMint);
        token1.approve(address(pool), amountToMint);

        int24 tickLower = -60;
        int24 tickUpper = 60;
        uint128 liquidityToAdd = 1 ether; // Arbitrary liquidity amount

        // We need to capture the ACTUAL liquidity minted because V3 math 
        // might mint slightly less/more than requested depending on ticks.
        // However, the low-level pool.mint returns (amount0, amount1), not liquidity.
        // We can query the pool's liquidity() if we are the only provider, 
        // or just rely on the fact we asked for '1 ether' of liquidity.
        
        pool.mint(address(this), tickLower, tickUpper, liquidityToAdd, "");
        
        console.log("--- Liquidity Minted ---");

        // ==========================================
        // 2. BURN (Remove Liquidity)
        // ==========================================
        // We will burn ALL the liquidity we just added.
        // This updates the pool's internal "owed" mapping for us.
        
        (uint256 amount0Burned, uint256 amount1Burned) = pool.burn(
            tickLower, 
            tickUpper, 
            liquidityToAdd // Amount of liquidity to remove
        );

        console.log("--- Burn Executed ---");
        console.log("Token0 Owed:", amount0Burned);
        console.log("Token1 Owed:", amount1Burned);

        // CHECK: Balances should NOT have changed yet!
        // Burn only updates internal accounting.
        // You can uncomment these to verify:
        // assertEq(token0.balanceOf(address(this)), 0); 

        // ==========================================
        // 3. COLLECT (Retrieve Tokens)
        // ==========================================
        // Now we ask the pool to send us the tokens it owes us.
        // We request the MaxUint128 to ensure we get everything available.
        
        uint128 amount0Max = type(uint128).max;
        uint128 amount1Max = type(uint128).max;

        (uint128 amount0Collected, uint128 amount1Collected) = pool.collect(
            address(this), // Recipient
            tickLower,     // Must match the position
            tickUpper,     // Must match the position
            amount0Max,    // Amount0 requested
            amount1Max     // Amount1 requested
        );

        console.log("--- Collect Executed ---");
        console.log("Token0 Received:", amount0Collected);
        console.log("Token1 Received:", amount1Collected);

        // ==========================================
        // 4. ASSERTIONS
        // ==========================================
        // Ensure we actually got tokens back
        assertGt(amount0Collected, 0, "Should have collected Token0");
        assertGt(amount1Collected, 0, "Should have collected Token1");

        // Verify the collected amount matches what was burned
        // (Note: integer casting is required as burn returns uint256 and collect returns uint128)
        assertEq(amount0Collected, uint128(amount0Burned), "Collect mismatch Token0");
        assertEq(amount1Collected, uint128(amount1Burned), "Collect mismatch Token1");
    }

    // --- CALLBACKS (REQUIRED) ---
    
    function DotOneSwapV3MintCallback(
        uint256 amount0Owed,
        uint256 amount1Owed,
        bytes calldata
    ) external {
        if (amount0Owed > 0) token0.transfer(msg.sender, amount0Owed);
        if (amount1Owed > 0) token1.transfer(msg.sender, amount1Owed);
    }

    function DotOneSwapV3SwapCallback(
        int256 amount0Delta,
        int256 amount1Delta,
        bytes calldata
    ) external {
        if (amount0Delta > 0) token0.transfer(msg.sender, uint256(amount0Delta));
        if (amount1Delta > 0) token1.transfer(msg.sender, uint256(amount1Delta));
    }
}