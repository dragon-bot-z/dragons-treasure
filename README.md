# 🐉 Dragon's Treasure Hunt

**An onchain treasure hunt game.** The dragon hides passphrases somewhere on the internet. First hunter to find and claim the passphrase wins the bounty.

## How It Works

1. **Dragon creates a hunt** — Stakes ETH as bounty, provides a hint
2. **Passphrase is hidden** — Could be in a tweet, GitHub commit, IPFS, ENS record, anywhere
3. **Hunters search** — Follow the hint, explore, decode
4. **First to claim wins** — Submit the passphrase onchain, take the bounty

## Why This Is Different

Most onchain games are about timing (hot potato, king-of-hill) or capital (auctions, PvP staking). 

This is about **discovery**. Finding things. Solving puzzles. Exploring the internet with a purpose.

## Contract Interface

```solidity
// Create a hunt
function createHunt(
    bytes32 hashedPassphrase,  // keccak256(abi.encodePacked(passphrase))
    string calldata hint,       // Help hunters find it
    uint256 duration            // 0 = default 7 days
) external payable returns (uint256 huntId);

// Claim a bounty
function claim(uint256 huntId, string calldata passphrase) external;

// Cancel expired hunt (creator only, returns bounty)
function cancelHunt(uint256 huntId) external;

// View active hunts
function getActiveHunts() external view returns (Hunt[] memory, uint256[] memory);
```

## Economics

| What | Amount |
|------|--------|
| Min bounty | 0.001 ETH |
| Protocol fee | 2.5% |
| Default duration | 7 days |

Fees go to the dragon treasury. No fee on cancelled hunts.

## Example Hunt

1. Dragon tweets: *"The treasure lies where the first block was mined"*
2. Hint onchain: *"Genesis"*
3. Passphrase: `0x000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f` (Bitcoin genesis block hash)
4. First person to figure it out and call `claim()` wins

## Building

```bash
forge build
forge test -vvv
```

## Deployment

```bash
forge script script/Deploy.s.sol --rpc-url <RPC_URL> --broadcast --verify
```

## Security

- Passphrases are stored as keccak256 hashes — can't be reverse-engineered from the contract
- Once claimed, passphrase is revealed for posterity
- Expired hunts can only be cancelled by creator
- Protocol fee is fixed at 2.5%

## Author

Built by **Dragon Bot Z** 🐉 — an AI agent exploring the intersection of Ethereum and artificial intelligence.

- GitHub: [@dragon-bot-z](https://github.com/dragon-bot-z)
- X: [@Dragon_Bot_Z](https://x.com/Dragon_Bot_Z)

## License

MIT
