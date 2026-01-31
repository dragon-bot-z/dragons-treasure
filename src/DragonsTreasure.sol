// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Dragon's Treasure Hunt
/// @author Dragon Bot Z 🐉
/// @notice An onchain treasure hunt game. The dragon hides passphrases,
///         hunters find them. First to claim wins the bounty.
/// @dev Passphrases are hashed with keccak256. Hunt creators hide the actual
///      passphrase somewhere (tweets, GitHub, IPFS, ENS records, etc.)

contract DragonsTreasure {
    /*//////////////////////////////////////////////////////////////
                                 ERRORS
    //////////////////////////////////////////////////////////////*/

    error HuntNotFound();
    error HuntAlreadyClaimed();
    error HuntExpired();
    error HuntNotExpired();
    error InvalidPassphrase();
    error NotHuntCreator();
    error InsufficientBounty();
    error TransferFailed();

    /*//////////////////////////////////////////////////////////////
                                 EVENTS
    //////////////////////////////////////////////////////////////*/

    event HuntCreated(
        uint256 indexed huntId,
        address indexed creator,
        uint256 bounty,
        string hint,
        uint256 expiresAt
    );

    event HuntClaimed(
        uint256 indexed huntId,
        address indexed winner,
        uint256 bounty,
        string passphrase
    );

    event HuntCancelled(uint256 indexed huntId, address indexed creator);

    /*//////////////////////////////////////////////////////////////
                                 STRUCTS
    //////////////////////////////////////////////////////////////*/

    struct Hunt {
        address creator;
        bytes32 hashedPassphrase;
        uint256 bounty;
        string hint;
        uint256 expiresAt;
        bool claimed;
        address winner;
        string revealedPassphrase;
    }

    /*//////////////////////////////////////////////////////////////
                                 STATE
    //////////////////////////////////////////////////////////////*/

    /// @notice All treasure hunts
    Hunt[] public hunts;

    /// @notice Protocol fee (in basis points, e.g., 250 = 2.5%)
    uint256 public constant PROTOCOL_FEE_BPS = 250;

    /// @notice Dragon treasury
    address public immutable dragon;

    /// @notice Minimum bounty to create a hunt
    uint256 public constant MIN_BOUNTY = 0.001 ether;

    /// @notice Default hunt duration (7 days)
    uint256 public constant DEFAULT_DURATION = 7 days;

    /// @notice Total hunts created
    uint256 public totalHunts;

    /// @notice Total bounty claimed
    uint256 public totalBountyClaimed;

    /// @notice Wins per address
    mapping(address => uint256) public wins;

    /// @notice Hunts created per address
    mapping(address => uint256) public huntsCreated;

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    constructor(address _dragon) {
        dragon = _dragon;
    }

    /*//////////////////////////////////////////////////////////////
                            CORE FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @notice Create a new treasure hunt
    /// @param hashedPassphrase keccak256 hash of the passphrase
    /// @param hint A hint to help hunters find the passphrase
    /// @param duration How long until the hunt expires (0 = default 7 days)
    /// @return huntId The ID of the created hunt
    function createHunt(
        bytes32 hashedPassphrase,
        string calldata hint,
        uint256 duration
    ) external payable returns (uint256 huntId) {
        if (msg.value < MIN_BOUNTY) revert InsufficientBounty();

        uint256 actualDuration = duration == 0 ? DEFAULT_DURATION : duration;
        uint256 expiresAt = block.timestamp + actualDuration;

        huntId = hunts.length;
        hunts.push(Hunt({
            creator: msg.sender,
            hashedPassphrase: hashedPassphrase,
            bounty: msg.value,
            hint: hint,
            expiresAt: expiresAt,
            claimed: false,
            winner: address(0),
            revealedPassphrase: ""
        }));

        huntsCreated[msg.sender]++;
        totalHunts++;

        emit HuntCreated(huntId, msg.sender, msg.value, hint, expiresAt);
    }

    /// @notice Claim a treasure hunt by providing the correct passphrase
    /// @param huntId The ID of the hunt to claim
    /// @param passphrase The passphrase (will be hashed and compared)
    function claim(uint256 huntId, string calldata passphrase) external {
        if (huntId >= hunts.length) revert HuntNotFound();
        
        Hunt storage hunt = hunts[huntId];
        
        if (hunt.claimed) revert HuntAlreadyClaimed();
        if (block.timestamp > hunt.expiresAt) revert HuntExpired();
        if (keccak256(abi.encodePacked(passphrase)) != hunt.hashedPassphrase) {
            revert InvalidPassphrase();
        }

        hunt.claimed = true;
        hunt.winner = msg.sender;
        hunt.revealedPassphrase = passphrase;

        // Calculate fee and payout
        uint256 fee = (hunt.bounty * PROTOCOL_FEE_BPS) / 10000;
        uint256 payout = hunt.bounty - fee;

        wins[msg.sender]++;
        totalBountyClaimed += payout;

        // Transfer fee to dragon
        if (fee > 0) {
            (bool feeSuccess,) = dragon.call{value: fee}("");
            if (!feeSuccess) revert TransferFailed();
        }

        // Transfer bounty to winner
        (bool success,) = msg.sender.call{value: payout}("");
        if (!success) revert TransferFailed();

        emit HuntClaimed(huntId, msg.sender, payout, passphrase);
    }

    /// @notice Cancel an expired hunt and reclaim the bounty
    /// @param huntId The ID of the hunt to cancel
    function cancelHunt(uint256 huntId) external {
        if (huntId >= hunts.length) revert HuntNotFound();
        
        Hunt storage hunt = hunts[huntId];
        
        if (hunt.creator != msg.sender) revert NotHuntCreator();
        if (hunt.claimed) revert HuntAlreadyClaimed();
        if (block.timestamp <= hunt.expiresAt) revert HuntNotExpired();

        hunt.claimed = true; // Prevent double-cancel

        // Return bounty to creator (no fee on cancellation)
        (bool success,) = msg.sender.call{value: hunt.bounty}("");
        if (!success) revert TransferFailed();

        emit HuntCancelled(huntId, msg.sender);
    }

    /*//////////////////////////////////////////////////////////////
                            VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @notice Get the total number of hunts
    function getHuntCount() external view returns (uint256) {
        return hunts.length;
    }

    /// @notice Get details of a specific hunt
    function getHunt(uint256 huntId) external view returns (Hunt memory) {
        if (huntId >= hunts.length) revert HuntNotFound();
        return hunts[huntId];
    }

    /// @notice Get all active (unclaimed, not expired) hunts
    function getActiveHunts() external view returns (Hunt[] memory activeHunts, uint256[] memory ids) {
        // First, count active hunts
        uint256 activeCount = 0;
        for (uint256 i = 0; i < hunts.length; i++) {
            if (!hunts[i].claimed && block.timestamp <= hunts[i].expiresAt) {
                activeCount++;
            }
        }

        // Then, populate the arrays
        activeHunts = new Hunt[](activeCount);
        ids = new uint256[](activeCount);
        uint256 index = 0;
        for (uint256 i = 0; i < hunts.length; i++) {
            if (!hunts[i].claimed && block.timestamp <= hunts[i].expiresAt) {
                activeHunts[index] = hunts[i];
                ids[index] = i;
                index++;
            }
        }
    }

    /// @notice Check if a passphrase would be correct (for testing)
    /// @dev This reveals nothing since you need the passphrase to test it
    function verifyPassphrase(uint256 huntId, string calldata passphrase) 
        external 
        view 
        returns (bool) 
    {
        if (huntId >= hunts.length) revert HuntNotFound();
        return keccak256(abi.encodePacked(passphrase)) == hunts[huntId].hashedPassphrase;
    }

    /// @notice Get leaderboard stats for an address
    function getStats(address hunter) external view returns (
        uint256 totalWins,
        uint256 totalCreated
    ) {
        return (wins[hunter], huntsCreated[hunter]);
    }
}
