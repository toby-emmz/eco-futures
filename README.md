# eco-futures

A decentralized carbon credit futures and forward contracts platform built on the Stacks blockchain, enabling price discovery and risk management for carbon credit markets.

## Overview

eco-futures is a Clarity smart contract that allows market participants to create, trade, and settle carbon credit futures contracts. The platform enables sellers and buyers to hedge against carbon credit price volatility while providing transparent price discovery mechanisms through blockchain technology.

## Features

- **Futures Contract Creation**: Sellers can create futures contracts specifying carbon credit amount, strike price, and expiration block
- **Collateralized Positions**: Both sellers and buyers must post collateral (20% of contract value) to ensure contract integrity
- **Bilateral Trading**: Buyers can enter open futures contracts, establishing long positions
- **Automated Settlement**: Contracts are settled at expiration based on oracle-provided settlement prices
- **Position Tracking**: Comprehensive tracking of user positions (long/short) across all contracts
- **Oracle Integration**: Authorized price oracles can submit settlement prices for contract resolution
- **Risk Management**: Collateral requirements and settlement mechanisms protect both parties
- **Contract Cancellation**: Sellers can cancel unfilled contracts and recover collateral
- **Emergency Controls**: Contract owner can pause/resume operations if needed

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity (Version 3)
- **Epoch**: Latest
- **Minimum Collateral**: 20% of contract value (strike price × carbon credits)
- **Collateral Token**: STX
- **Price Oracle**: Role-based authorization system

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development tool
- [Node.js](https://nodejs.org/) (v14 or higher)
- [Git](https://git-scm.com/)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd eco-futures
```

2. Navigate to the contract directory:
```bash
cd eco-futures_contract
```

3. Install dependencies:
```bash
npm install
```

4. Verify contract syntax:
```bash
clarinet check
```

5. Run tests (if available):
```bash
clarinet test
```

## Usage Examples

### Creating a Futures Contract

A seller creates a futures contract for 1000 carbon credits at a strike price of 100 micro-STX per credit, expiring at block height 150000:

```clarity
(contract-call? .eco-futures create-futures-contract u1000 u100 u150000)
;; Returns: (ok u1) - contract ID 1
;; Required collateral: (1000 * 100 * 20%) = 20,000 micro-STX
```

### Entering a Futures Contract

A buyer enters an existing futures contract:

```clarity
(contract-call? .eco-futures enter-futures-contract u1)
;; Returns: (ok true)
;; Required collateral: 20,000 micro-STX (matching seller's collateral)
```

### Settling a Contract

After expiry, anyone can trigger settlement (requires oracle price data):

```clarity
;; First, oracle sets settlement price
(contract-call? .eco-futures set-settlement-price u150000 u120)

;; Then settle the contract
(contract-call? .eco-futures settle-futures-contract u1)
;; Returns: (ok true)
;; Settlement price (120) > Strike price (100): buyer profits
```

### Canceling an Unfilled Contract

A seller cancels a contract that hasn't been entered:

```clarity
(contract-call? .eco-futures cancel-futures-contract u1)
;; Returns: (ok true)
;; Collateral returned to seller
```

### Querying Contract Data

Get details of a specific futures contract:

```clarity
(contract-call? .eco-futures get-futures-contract u1)
;; Returns contract details including seller, buyer, prices, expiry, etc.
```

Check user position:

```clarity
(contract-call? .eco-futures get-user-position 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM u1)
;; Returns position type ("long" or "short") and active status
```

## Contract Functions Documentation

### Public Functions

#### create-futures-contract
Creates a new futures contract offer.

**Parameters:**
- `carbon-credits` (uint): Number of carbon credits in the contract
- `strike-price` (uint): Price per credit in micro-STX
- `expiry-block` (uint): Block height at which contract expires

**Returns:** `(response uint uint)` - Contract ID on success

**Collateral Required:** `(carbon-credits * strike-price * 20%) / 100`

#### enter-futures-contract
Allows a buyer to enter an existing futures contract.

**Parameters:**
- `contract-id` (uint): ID of the contract to enter

**Returns:** `(response bool uint)`

**Collateral Required:** Equal to seller's collateral

#### settle-futures-contract
Settles an expired contract based on oracle settlement price.

**Parameters:**
- `contract-id` (uint): ID of the contract to settle

**Returns:** `(response bool uint)`

**Settlement Logic:**
- If settlement price > strike price: buyer receives profit
- If settlement price < strike price: seller receives profit
- Profit/loss distributed from total collateral pool

#### cancel-futures-contract
Cancels an unfilled contract (no buyer) before expiry.

**Parameters:**
- `contract-id` (uint): ID of the contract to cancel

**Returns:** `(response bool uint)`

**Requirements:** Only seller can cancel; no buyer must have entered

#### set-settlement-price
Oracle function to set the settlement price at a specific block height.

**Parameters:**
- `height` (uint): Block height for settlement
- `price` (uint): Price per carbon credit in micro-STX

**Returns:** `(response bool uint)`

**Authorization:** Only authorized price oracles

### Read-Only Functions

#### get-futures-contract
Retrieves complete details of a futures contract.

**Parameters:**
- `contract-id` (uint): Contract ID

**Returns:** Optional contract data including seller, buyer, prices, expiry, settlement status

#### get-user-position
Gets a user's position in a specific contract.

**Parameters:**
- `user` (principal): User address
- `contract-id` (uint): Contract ID

**Returns:** Optional position data with type and active status

#### get-settlement-price
Retrieves the settlement price for a specific block height.

**Parameters:**
- `height` (uint): Block height

**Returns:** Optional price value

#### is-price-oracle
Checks if an address is authorized as a price oracle.

**Parameters:**
- `address` (principal): Address to check

**Returns:** `bool`

#### is-paused
Returns whether the contract is currently paused.

**Returns:** `bool`

#### calculate-collateral
Calculates required collateral for given contract parameters.

**Parameters:**
- `carbon-credits` (uint): Number of credits
- `strike-price` (uint): Price per credit

**Returns:** `uint` - Required collateral amount

### Admin Functions

#### add-price-oracle
Authorizes an address as a price oracle.

**Parameters:**
- `oracle` (principal): Oracle address

**Authorization:** Contract owner only

#### remove-price-oracle
Removes oracle authorization.

**Parameters:**
- `oracle` (principal): Oracle address

**Authorization:** Contract owner only

#### pause-contract
Pauses contract operations (emergency function).

**Authorization:** Contract owner only

#### resume-contract
Resumes contract operations.

**Authorization:** Contract owner only

## Deployment Guide

### Local Deployment (Devnet)

1. Start Clarinet console:
```bash
clarinet console
```

2. Deploy the contract:
```clarity
(contract-deploy .eco-futures)
```

3. Initialize by adding price oracle:
```clarity
(contract-call? .eco-futures add-price-oracle tx-sender)
```

### Testnet Deployment

1. Configure testnet settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deploy --testnet
```

3. Verify deployment on [Stacks Explorer](https://explorer.stacks.co/?chain=testnet)

### Mainnet Deployment

1. Review and audit all contract code thoroughly

2. Configure mainnet settings in `settings/Mainnet.toml`

3. Deploy using Clarinet:
```bash
clarinet deploy --mainnet
```

4. Initialize contract:
   - Add authorized price oracles
   - Verify all parameters
   - Test with small transactions first

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Action requires contract owner |
| u101 | err-not-found | Contract or data not found |
| u102 | err-already-exists | Buyer already exists for contract |
| u103 | err-expired | Contract has expired |
| u104 | err-not-expired | Contract has not yet expired |
| u105 | err-unauthorized | Unauthorized action |
| u106 | err-insufficient-collateral | Insufficient collateral provided |
| u107 | err-invalid-amount | Invalid carbon credit amount |
| u108 | err-contract-not-active | Contract is paused |
| u109 | err-already-settled | Contract already settled |
| u110 | err-invalid-price | Invalid price value |

## Security Considerations

### Auditing
- This contract has not been professionally audited
- Conduct thorough security audits before mainnet deployment
- Test extensively on testnet with various scenarios

### Oracle Security
- Price oracles are centralized trust points
- Only authorize trusted oracle providers
- Consider implementing multiple oracle consensus mechanisms
- Monitor oracle submissions for anomalies

### Collateral Management
- 20% collateral requirement may not cover extreme price movements
- Consider implementing dynamic collateral requirements
- Monitor collateral adequacy based on market volatility

### Access Controls
- Contract owner has significant privileges (pause/oracle management)
- Consider implementing multi-signature controls for production
- Use timelock mechanisms for critical admin functions

### Settlement Risks
- Settlement depends on oracle price availability
- Ensure oracle prices are submitted before settlement attempts
- Handle cases where settlement prices may be delayed

### Known Limitations
- No mechanism for early settlement or position transfer
- Fixed collateral percentage (not adjustable per contract)
- Settlement price must be set exactly at expiry block height
- No partial contract fulfillment

## Development

### Project Structure
```
eco-futures/
├── eco-futures_contract/
│   ├── contracts/
│   │   └── eco-futures.clar      # Main contract
│   ├── settings/
│   │   ├── Devnet.toml
│   │   ├── Testnet.toml
│   │   └── Mainnet.toml
│   ├── Clarinet.toml              # Project configuration
│   └── package.json
└── README.md
```

### Testing Strategy

Recommended test scenarios:
1. Contract creation with various parameters
2. Multiple buyers attempting to enter same contract
3. Settlement calculations for profit/loss scenarios
4. Cancellation edge cases
5. Oracle authorization and price submission
6. Pause/resume functionality
7. Collateral calculation accuracy
8. Expiry validation

### Contributing

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request with detailed description

## License

Please refer to the LICENSE file in the repository for licensing information.

## Support

For questions, issues, or contributions:
- Open an issue on GitHub
- Review existing documentation
- Check Clarity language documentation at [clarity-lang.org](https://clarity-lang.org)

## Disclaimer

This smart contract is provided as-is. Users should conduct their own due diligence and security audits before deploying to mainnet or trading significant value. Carbon credit futures involve financial risk, and participants should understand the mechanisms and risks before participating.
