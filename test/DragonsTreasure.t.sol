// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test, console2} from "forge-std/Test.sol";
import {DragonsTreasure} from "../src/DragonsTreasure.sol";

contract DragonsTreasureTest is Test {
    DragonsTreasure public treasure;
    
    address dragon = makeAddr("dragon");
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    
    string constant PASSPHRASE = "the dragon guards the treasure";
    bytes32 hashedPassphrase;
    
    function setUp() public {
        treasure = new DragonsTreasure(dragon);
        hashedPassphrase = keccak256(abi.encodePacked(PASSPHRASE));
        
        vm.deal(alice, 10 ether);
        vm.deal(bob, 10 ether);
    }

    /*//////////////////////////////////////////////////////////////
                            CREATE HUNT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_CreateHunt() public {
        vm.prank(alice);
        uint256 huntId = treasure.createHunt{value: 1 ether}(
            hashedPassphrase,
            "Look where dragons sleep",
            0 // default duration
        );
        
        assertEq(huntId, 0);
        assertEq(treasure.getHuntCount(), 1);
        
        DragonsTreasure.Hunt memory hunt = treasure.getHunt(huntId);
        assertEq(hunt.creator, alice);
        assertEq(hunt.bounty, 1 ether);
        assertEq(hunt.hint, "Look where dragons sleep");
        assertFalse(hunt.claimed);
        assertEq(hunt.expiresAt, block.timestamp + 7 days);
    }

    function test_CreateHunt_CustomDuration() public {
        vm.prank(alice);
        uint256 huntId = treasure.createHunt{value: 1 ether}(
            hashedPassphrase,
            "Quick hunt!",
            1 hours
        );
        
        DragonsTreasure.Hunt memory hunt = treasure.getHunt(huntId);
        assertEq(hunt.expiresAt, block.timestamp + 1 hours);
    }

    function test_CreateHunt_RevertInsufficientBounty() public {
        vm.prank(alice);
        vm.expectRevert(DragonsTreasure.InsufficientBounty.selector);
        treasure.createHunt{value: 0.0001 ether}(
            hashedPassphrase,
            "Too cheap",
            0
        );
    }

    /*//////////////////////////////////////////////////////////////
                              CLAIM TESTS
    //////////////////////////////////////////////////////////////*/

    function test_Claim() public {
        // Create hunt
        vm.prank(alice);
        uint256 huntId = treasure.createHunt{value: 1 ether}(
            hashedPassphrase,
            "Find it!",
            0
        );
        
        // Claim it
        uint256 bobBalanceBefore = bob.balance;
        uint256 dragonBalanceBefore = dragon.balance;
        
        vm.prank(bob);
        treasure.claim(huntId, PASSPHRASE);
        
        // Check hunt state
        DragonsTreasure.Hunt memory hunt = treasure.getHunt(huntId);
        assertTrue(hunt.claimed);
        assertEq(hunt.winner, bob);
        assertEq(hunt.revealedPassphrase, PASSPHRASE);
        
        // Check balances (2.5% fee)
        uint256 fee = (1 ether * 250) / 10000; // 0.025 ether
        uint256 payout = 1 ether - fee; // 0.975 ether
        
        assertEq(bob.balance, bobBalanceBefore + payout);
        assertEq(dragon.balance, dragonBalanceBefore + fee);
        
        // Check stats
        assertEq(treasure.wins(bob), 1);
        assertEq(treasure.totalBountyClaimed(), payout);
    }

    function test_Claim_RevertInvalidPassphrase() public {
        vm.prank(alice);
        uint256 huntId = treasure.createHunt{value: 1 ether}(
            hashedPassphrase,
            "Find it!",
            0
        );
        
        vm.prank(bob);
        vm.expectRevert(DragonsTreasure.InvalidPassphrase.selector);
        treasure.claim(huntId, "wrong passphrase");
    }

    function test_Claim_RevertAlreadyClaimed() public {
        vm.prank(alice);
        uint256 huntId = treasure.createHunt{value: 1 ether}(
            hashedPassphrase,
            "Find it!",
            0
        );
        
        vm.prank(bob);
        treasure.claim(huntId, PASSPHRASE);
        
        // Try to claim again
        vm.prank(alice);
        vm.expectRevert(DragonsTreasure.HuntAlreadyClaimed.selector);
        treasure.claim(huntId, PASSPHRASE);
    }

    function test_Claim_RevertExpired() public {
        vm.prank(alice);
        uint256 huntId = treasure.createHunt{value: 1 ether}(
            hashedPassphrase,
            "Find it!",
            1 hours
        );
        
        // Fast forward past expiry
        vm.warp(block.timestamp + 2 hours);
        
        vm.prank(bob);
        vm.expectRevert(DragonsTreasure.HuntExpired.selector);
        treasure.claim(huntId, PASSPHRASE);
    }

    function test_Claim_RevertHuntNotFound() public {
        vm.prank(bob);
        vm.expectRevert(DragonsTreasure.HuntNotFound.selector);
        treasure.claim(999, PASSPHRASE);
    }

    /*//////////////////////////////////////////////////////////////
                           CANCEL HUNT TESTS
    //////////////////////////////////////////////////////////////*/

    function test_CancelHunt() public {
        vm.prank(alice);
        uint256 huntId = treasure.createHunt{value: 1 ether}(
            hashedPassphrase,
            "Find it!",
            1 hours
        );
        
        // Fast forward past expiry
        vm.warp(block.timestamp + 2 hours);
        
        uint256 aliceBalanceBefore = alice.balance;
        
        vm.prank(alice);
        treasure.cancelHunt(huntId);
        
        // Full refund, no fee
        assertEq(alice.balance, aliceBalanceBefore + 1 ether);
    }

    function test_CancelHunt_RevertNotExpired() public {
        vm.prank(alice);
        uint256 huntId = treasure.createHunt{value: 1 ether}(
            hashedPassphrase,
            "Find it!",
            1 hours
        );
        
        vm.prank(alice);
        vm.expectRevert(DragonsTreasure.HuntNotExpired.selector);
        treasure.cancelHunt(huntId);
    }

    function test_CancelHunt_RevertNotCreator() public {
        vm.prank(alice);
        uint256 huntId = treasure.createHunt{value: 1 ether}(
            hashedPassphrase,
            "Find it!",
            1 hours
        );
        
        vm.warp(block.timestamp + 2 hours);
        
        vm.prank(bob);
        vm.expectRevert(DragonsTreasure.NotHuntCreator.selector);
        treasure.cancelHunt(huntId);
    }

    /*//////////////////////////////////////////////////////////////
                            VIEW FUNCTION TESTS
    //////////////////////////////////////////////////////////////*/

    function test_GetActiveHunts() public {
        // Create 3 hunts
        vm.startPrank(alice);
        treasure.createHunt{value: 1 ether}(hashedPassphrase, "Hunt 1", 0);
        treasure.createHunt{value: 1 ether}(hashedPassphrase, "Hunt 2", 1 hours);
        treasure.createHunt{value: 1 ether}(hashedPassphrase, "Hunt 3", 0);
        vm.stopPrank();
        
        // Claim hunt 0
        vm.prank(bob);
        treasure.claim(0, PASSPHRASE);
        
        // Expire hunt 1
        vm.warp(block.timestamp + 2 hours);
        
        // Only hunt 2 should be active
        (DragonsTreasure.Hunt[] memory activeHunts, uint256[] memory ids) = treasure.getActiveHunts();
        
        assertEq(activeHunts.length, 1);
        assertEq(ids[0], 2);
        assertEq(activeHunts[0].hint, "Hunt 3");
    }

    function test_VerifyPassphrase() public {
        vm.prank(alice);
        uint256 huntId = treasure.createHunt{value: 1 ether}(
            hashedPassphrase,
            "Find it!",
            0
        );
        
        assertTrue(treasure.verifyPassphrase(huntId, PASSPHRASE));
        assertFalse(treasure.verifyPassphrase(huntId, "wrong"));
    }

    function test_GetStats() public {
        // Alice creates 2 hunts
        vm.startPrank(alice);
        treasure.createHunt{value: 1 ether}(hashedPassphrase, "Hunt 1", 0);
        treasure.createHunt{value: 1 ether}(
            keccak256(abi.encodePacked("secret2")), 
            "Hunt 2", 
            0
        );
        vm.stopPrank();
        
        // Bob wins both
        vm.startPrank(bob);
        treasure.claim(0, PASSPHRASE);
        treasure.claim(1, "secret2");
        vm.stopPrank();
        
        (uint256 bobWins, uint256 bobCreated) = treasure.getStats(bob);
        assertEq(bobWins, 2);
        assertEq(bobCreated, 0);
        
        (uint256 aliceWins, uint256 aliceCreated) = treasure.getStats(alice);
        assertEq(aliceWins, 0);
        assertEq(aliceCreated, 2);
    }

    /*//////////////////////////////////////////////////////////////
                            FUZZ TESTS
    //////////////////////////////////////////////////////////////*/

    function testFuzz_Claim(string memory passphrase) public {
        vm.assume(bytes(passphrase).length > 0);
        
        bytes32 hash = keccak256(abi.encodePacked(passphrase));
        
        vm.prank(alice);
        uint256 huntId = treasure.createHunt{value: 1 ether}(
            hash,
            "Fuzz hunt",
            0
        );
        
        vm.prank(bob);
        treasure.claim(huntId, passphrase);
        
        DragonsTreasure.Hunt memory hunt = treasure.getHunt(huntId);
        assertTrue(hunt.claimed);
        assertEq(hunt.winner, bob);
    }
}
