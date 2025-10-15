# CommoNet - Blockchain Commodity Exchange 🗂️

A decentralized commodity trading platform built on Stacks that enables tokenized trading of oil, gas, and metals.

## Overview

CommoNet is a revolutionary blockchain-based commodity exchange that tokenizes physical commodities like crude oil, natural gas, and precious metals. The platform enables fractional ownership, transparent price discovery, and global accessibility to commodity markets.

## Features

### Commodity Tokenization
- **Oil Tokens (COIL)**: Tokenized crude oil with barrel-based units
- **Gas Tokens (CGAS)**: Tokenized natural gas with standard cubic feet units
- **Metal Tokens (CMETAL)**: Tokenized precious metals (gold, silver, platinum) with ounce-based units
- **Fractional Ownership**: Trade partial quantities of commodities
- **Quality Grades**: Support for different commodity grades and specifications

### Trading Engine
- **Order Book System**: Limit and market orders with price-time priority
- **Real-time Trading**: Instant order matching and execution
- **Price Discovery**: Transparent market-driven pricing
- **Settlement**: Automated clearing and settlement of trades
- **Liquidity Pools**: Enhanced liquidity through aggregated orders

## Smart Contracts

### 1. Commodity Tokens (`commodity-tokens.clar`)
The core tokenization contract that handles:
- Commodity token creation and minting
- Token metadata and specifications
- Supply management and tracking
- Quality grade assignments
- Fractional unit calculations
- Token transfers and balances

### 2. Commodity Exchange (`commodity-exchange.clar`)
The trading engine contract that manages:
- Order placement and management
- Order book maintenance
- Trade matching and execution
- Price calculation algorithms
- Settlement and clearing
- Trading fee collection
- Market statistics and analytics

## Architecture

```
┌─────────────────────┐    ┌──────────────────────────┐
│  Commodity Tokens   │    │   Commodity Exchange    │
│                     │    │                          │
│ • Token Creation    │    │ • Order Management       │
│ • Minting/Burning   │    │ • Trade Matching         │
│ • Metadata Mgmt     │    │ • Price Discovery        │
│ • Quality Grades    │    │ • Settlement             │
│ • Fractional Units  │    │ • Fee Collection         │
└─────────────────────┘    └──────────────────────────┘
```

## Supported Commodities

### Energy Commodities
- **Crude Oil**: Light Sweet Crude, Heavy Crude, Brent Crude
- **Natural Gas**: Pipeline Gas, LNG, Compressed Natural Gas
- **Refined Products**: Gasoline, Diesel, Jet Fuel

### Precious Metals
- **Gold**: 24K, 22K, 18K purity levels
- **Silver**: .999 fine silver, sterling silver
- **Platinum**: Industrial grade, investment grade
- **Palladium**: Automotive grade, jewelry grade

### Industrial Metals
- **Copper**: High-grade copper, cathode copper
- **Aluminum**: Primary aluminum, recycled aluminum
- **Steel**: Carbon steel, stainless steel
- **Zinc**: Special High Grade (SHG) zinc

## Key Features

### Token Standards
- ERC-20 compatible token structure
- Metadata extensions for commodity specifications
- Divisibility support for fractional trading
- Quality assurance and certification tracking

### Trading Features
- Multiple order types (market, limit, stop)
- Advanced order matching algorithms
- Real-time price feeds and market data
- Automated settlement and clearing
- Multi-collateral support

### Risk Management
- Position limits and risk controls
- Margin requirements and calculations
- Collateral management
- Default protection mechanisms

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js (for testing framework)
- Stacks wallet for interaction

### Installation

```bash
# Clone the repository
git clone <your-repo-url>
cd commonet

# Install dependencies
npm install

# Check contract syntax
clarinet check
```

### Testing

```bash
# Run all tests
clarinet test

# Run specific test suite
clarinet test tests/commodity-tokens.test.ts
clarinet test tests/commodity-exchange.test.ts
```

### Deployment

```bash
# Deploy to devnet
clarinet integrate

# Deploy to testnet (configure in settings/Testnet.toml)
clarinet deploy --testnet

# Deploy to mainnet (configure in settings/Mainnet.toml)
clarinet deploy --mainnet
```

## Usage Examples

### Creating Commodity Tokens
```clarity
;; Create oil tokens representing 1000 barrels of crude oil
(contract-call? .commodity-tokens create-commodity-token 
    "oil" "COIL" u1000 "crude-oil-wti" u42000) ;; 42 gallons per barrel

;; Create gold tokens representing 100 ounces
(contract-call? .commodity-tokens create-commodity-token 
    "gold" "CGOLD" u100 "24k-gold" u31103) ;; grams per ounce
```

### Trading Operations
```clarity
;; Place a buy order for 50 oil tokens at $75 per token
(contract-call? .commodity-exchange place-buy-order 
    "oil" u50 u75000000) ;; Price in microSTX

;; Place a sell order for 25 gold tokens at $2000 per token  
(contract-call? .commodity-exchange place-sell-order 
    "gold" u25 u2000000000) ;; Price in microSTX
```

### Market Data
```clarity
;; Get current market price for oil
(contract-call? .commodity-exchange get-current-price "oil")

;; Get order book for gold
(contract-call? .commodity-exchange get-order-book "gold")
```

## Tokenomics

### Token Supply
- **Dynamic Supply**: Tokens minted based on physical commodity backing
- **Reserve Requirements**: Physical or financial backing for each token
- **Supply Audits**: Regular verification of backing reserves

### Trading Fees
- **Maker Fee**: 0.1% for limit orders that add liquidity
- **Taker Fee**: 0.2% for market orders that remove liquidity
- **Settlement Fee**: 0.05% for successful trade completion

### Governance
- **Protocol Upgrades**: Community voting on contract improvements
- **Parameter Changes**: Governance control over fees and limits
- **Emergency Actions**: Admin controls for system protection

## Market Data & Analytics

### Price Feeds
- Real-time spot prices for all commodities
- Historical price charts and trends
- Market depth and liquidity metrics
- Trading volume and activity statistics

### Market Making
- Automated market makers for enhanced liquidity
- Dynamic spread adjustments based on volatility
- Inventory management for balanced markets

## Security Features

### Contract Security
- Multi-signature controls for admin functions
- Time-locked upgrades for transparency
- Emergency pause functionality
- Comprehensive input validation

### Trade Security
- Atomic swap guarantees
- Front-running protection
- MEV resistance mechanisms
- Fair ordering protocols

## Compliance & Regulation

### KYC/AML Integration
- Identity verification requirements
- Transaction monitoring and reporting
- Suspicious activity detection
- Regulatory compliance tools

### Physical Settlement
- Warehouse receipt integration
- Delivery and logistics coordination
- Quality inspection and certification
- Insurance and risk management

## API Integration

### REST API Endpoints
- Market data and price feeds
- Order management and trading
- Portfolio and position tracking
- Transaction history and reporting

### WebSocket Feeds
- Real-time market data streams
- Order book updates
- Trade execution notifications
- Account activity alerts

## Roadmap

### Phase 1: Core Platform (Q1 2024)
- Basic commodity tokenization
- Simple trading engine
- Essential market features

### Phase 2: Advanced Trading (Q2 2024)
- Complex order types
- Margin trading capabilities
- Advanced analytics dashboard

### Phase 3: Physical Settlement (Q3 2024)
- Warehouse integration
- Physical delivery options
- Quality assurance systems

### Phase 4: Global Expansion (Q4 2024)
- Multi-chain deployment
- International market access
- Regulatory compliance expansion

## Contributing

1. Fork the repository
2. Create your feature branch
3. Add comprehensive tests
4. Ensure all tests pass with `clarinet test`
5. Submit a pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For questions and support:
- GitHub Issues: Technical problems and feature requests
- Discord: Community discussions and support
- Email: support@commonet.exchange

## Disclaimer

Commodity trading involves substantial risk. Past performance is not indicative of future results. Please conduct thorough research and consider consulting with financial advisors before trading.

---

**CommoNet** - Democratizing Global Commodity Markets 🌍⚡