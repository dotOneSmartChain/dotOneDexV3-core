// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";


interface IDotOneSwapV3Factory {
    function createPool(address tokenA, address tokenB, uint24 fee) external returns (address pool);
}

contract DotOneSwapFactoryV3 is Script {

    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        bytes memory factoryBytecode = vm.getCode("DotOneSwapV3Factory.sol:DotOneSwapV3Factory");
        // 2. Deploy using low-level assembly (CREATE2 or CREATE)
        address factoryAddress;
        assembly {
            // create(value, offset, length)
            factoryAddress := create(0, add(factoryBytecode, 0x20), mload(factoryBytecode))
        }
        
        require(factoryAddress != address(0), "Factory deployment failed");
        console.log("DotOneSwapV3Factory deployed at:", factoryAddress);
        vm.stopBroadcast();
    }
    
}