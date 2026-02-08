## Overview

RiskX is a decentralized insurance derivatives marketplace built on the Stacks blockchain using Clarity smart contracts. The platform enables users to trade risk exposure through insurance derivatives, providing a decentralized alternative to traditional insurance markets.

## Features

- **Risk Pool Creation**: Users can create insurance pools for various risk categories
- **Premium Collection**: Automated premium collection and distribution mechanisms
- **Claims Processing**: Decentralized claims submission and validation system
- **Risk Assessment**: Dynamic risk scoring and premium calculation
- **Liquidity Provision**: Users can provide liquidity to insurance pools
- **Derivatives Trading**: Buy and sell insurance derivatives based on underlying risks

## Smart Contract Architecture

### Core Components

1. **Risk Marketplace Contract** (`risk-marketplace.clar`)
   - Main contract handling all marketplace operations
   - Risk pool management
   - Premium calculations and distributions
   - Claims processing workflow
   - User position tracking

## How It Works

### Creating Risk Pools
1. Users can create new risk pools by specifying:
   - Risk category and description
   - Maximum coverage amount
   - Base premium rate
   - Pool duration
   - Minimum backing required

### Purchasing Coverage
1. Users browse available risk pools
2. Calculate premium based on coverage amount and risk assessment
3. Pay premium to enter coverage position
4. Receive coverage NFT as proof of insurance

### Providing Liquidity
1. Liquidity providers can back risk pools
2. Earn yield from premiums collected
3. Share in profits when claims are lower than premiums
4. Take on risk of paying out valid claims

### Filing Claims
1. Covered users can file claims against their policies
2. Claims require validation period and community consensus
3. Valid claims are paid from the pool's liquid reserves
4. Claims affect pool's risk assessment and future premiums

## Contract Functions

### Public Functions
- `create-risk-pool`: Create a new insurance risk pool
- `purchase-coverage`: Buy insurance coverage from a pool
- `provide-liquidity`: Add liquidity to back a risk pool
- `file-claim`: Submit an insurance claim
- `validate-claim`: Community validation of claims
- `withdraw-liquidity`: Remove liquidity from pools
- `calculate-premium`: Get premium quote for coverage

### Read-Only Functions
- `get-pool-info`: Retrieve pool details and stats
- `get-user-positions`: Get user's coverage and liquidity positions
- `get-pool-liquidity`: Check available liquidity in pools
- `get-claim-details`: View claim information and status

## Installation & Setup

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js and npm
- Git

### Getting Started

1. Clone the repository:
```bash
git clone <repository-url>
cd RiskX
```

2. Install dependencies:
```bash
npm install
```

3. Check contracts:
```bash
clarinet check
```

4. Run tests:
```bash
clarinet test
```

## Usage Examples

### Creating a Risk Pool
```clarity
(contract-call? .risk-marketplace create-risk-pool
  "Natural Disaster Coverage"
  u10000000  ;; 10,000 STX max coverage
  u500       ;; 5% base premium rate
  u52560     ;; 1 year duration (blocks)
  u1000000   ;; 1,000 STX minimum backing
)
```

### Purchasing Coverage
```clarity
(contract-call? .risk-marketplace purchase-coverage
  u1          ;; pool-id
  u100000     ;; 1,000 STX coverage amount
)
```

## Security Considerations

- All functions include proper authorization checks
- Premium calculations prevent overflow/underflow
- Claims require validation period to prevent fraud
- Pool liquidity is protected through minimum backing requirements
- User positions are tracked to prevent double-spending

## Risk Factors

- **Smart Contract Risk**: Bugs or vulnerabilities in contract code
- **Oracle Risk**: Dependence on external data for claim validation
- **Liquidity Risk**: Insufficient pool liquidity for large claims
- **Governance Risk**: Community-based claim validation challenges

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make changes and add tests
4. Run `clarinet check` to validate contracts
5. Submit a pull request

## License

MIT License - see LICENSE file for details

## Support

For questions and support, please open an issue on GitHub or contact the development team.