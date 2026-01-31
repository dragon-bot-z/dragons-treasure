// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console2} from "forge-std/Script.sol";
import {DragonsTreasure} from "../src/DragonsTreasure.sol";

contract DeployScript is Script {
    function run() public returns (DragonsTreasure treasure) {
        // Dragon treasury address (deployer)
        address dragon = msg.sender;
        
        vm.startBroadcast();
        
        treasure = new DragonsTreasure(dragon);
        
        console2.log("DragonsTreasure deployed to:", address(treasure));
        console2.log("Dragon treasury:", dragon);
        
        vm.stopBroadcast();
    }
}
