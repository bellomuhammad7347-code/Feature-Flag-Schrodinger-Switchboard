# Feature Flag Schrodinger Switchboard

A quantum-inspired feature flag management system built on the Stacks blockchain using Clarity smart contracts. This system keeps features in a superposition of states—both on and off—depending on who's asking, creating a uniquely flexible experimentation framework.

## Overview

The Feature Flag Schrodinger Switchboard is a decentralized feature flag management platform that enables sophisticated user cohort assignments and feature lifecycle management. Named after the famous thought experiment, this system acknowledges that features can exist in multiple states simultaneously, with their actual state determined only upon observation by specific users.

## Core Concepts

### Quantum Feature States
Features aren't simply on or off. They exist in a state determined by:
- User cohort assignments
- Experiment configurations
- Time-based triggers
- Observer context

### Decentralized Control
All feature flag configurations and cohort assignments are stored on-chain, ensuring:
- Transparency in feature rollouts
- Immutable audit trails
- Decentralized decision-making
- Cryptographic verification of feature states

## System Architecture

The system consists of two primary smart contracts:

### 1. Cohort Confusion Engine (`cohort-confusion-engine.clar`)
Manages user cohort assignments and experimentation logic.

**Key Features:**
- Assigns users to overlapping, dynamically-named experiments
- Supports multiple simultaneous experiment participation
- Provides cohort membership verification
- Enables weighted cohort distribution
- Tracks experiment metadata and ownership

**Primary Functions:**
- Create and manage experiments
- Assign users to cohorts
- Query cohort membership
- Manage overlapping experiment participation

### 2. Flag Expiry Procrastinator (`flag-expiry-procrastinator.clar`)
Handles feature flag lifecycle management with strategic timing.

**Key Features:**
- Schedules cleanups exclusively during peak launches
- Manages feature flag expiration policies
- Coordinates flag removal timing
- Tracks flag usage and dependencies

**Primary Functions:**
- Create and toggle feature flags
- Schedule flag expirations
- Manage cleanup windows
- Track flag dependencies

## Use Cases

### A/B Testing at Scale
Create overlapping experiments to test multiple feature combinations simultaneously across different user segments.

### Gradual Rollouts
Deploy features to specific cohorts before wider release, with cryptographic proof of the rollout strategy.

### Feature Sunset Management
Schedule feature deprecation during strategic windows to minimize user impact.

### Emergency Toggles
Quickly disable problematic features across all cohorts with on-chain verification.

## Technical Details

### Built With
- **Clarity**: Smart contract language for Stacks blockchain
- **Stacks Blockchain**: Bitcoin-secured blockchain with smart contract capabilities
- **Clarinet**: Development tooling for Clarity smart contracts

### Contract Standards
- No cross-contract calls (standalone operation)
- Pure Clarity implementation without external trait dependencies
- Gas-optimized for frequent read operations
- Battle-tested error handling patterns

## Getting Started

### Prerequisites
- Clarinet installed
- Stacks wallet
- Basic understanding of Clarity smart contracts

### Installation
```bash
# Clone the repository
git clone <repository-url>

# Navigate to project directory
cd Feature-Flag-Schrodinger-Switchboard

# Check contract syntax
clarinet check

# Run tests
clarinet test
```

### Contract Deployment
```bash
# Deploy to testnet
clarinet deploy --testnet

# Deploy to mainnet
clarinet deploy --mainnet
```

## Contract Interactions

### Creating an Experiment
```clarity
(contract-call? .cohort-confusion-engine create-experiment 
  "experiment-name" 
  u1000 
  "Experiment description")
```

### Creating a Feature Flag
```clarity
(contract-call? .flag-expiry-procrastinator create-flag
  "feature-name"
  true
  (optional u1000000))
```

### Checking User Cohort
```clarity
(contract-call? .cohort-confusion-engine check-cohort-membership
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
  "experiment-name"
  u1)
```

## Security Considerations

- All state changes require authorized principals
- Feature flags include owner verification
- Cohort assignments are cryptographically verifiable
- Experiment metadata is immutable once created
- Emergency shutdown mechanisms included

## Development Roadmap

- [ ] Multi-signature experiment approval
- [ ] Advanced weighted cohort distribution
- [ ] Cross-experiment dependency management
- [ ] Analytics integration
- [ ] Governance token implementation

## Contributing

Contributions are welcome! Please ensure:
- All contracts pass `clarinet check`
- New features include comprehensive tests
- Documentation is updated accordingly
- Code follows existing patterns and conventions

## License

This project is open source and available under the MIT License.

## Support

For questions, issues, or feature requests, please open an issue in the repository.

---

*"The feature is both enabled and disabled until the user observes it."*
