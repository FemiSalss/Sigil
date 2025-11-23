# Sigil - Peer-to-Peer Mutual Insurance Protocol

Sigil is a decentralized insurance protocol built on the Stacks blockchain that enables communities to create and manage mutual insurance pools. Members stake STX tokens, receive coverage, and collectively vote on claims using a transparent, democratic process.

## Overview

Sigil revolutionizes insurance by removing traditional intermediaries and placing control directly in the hands of the community. Through stake-weighted voting and smart contract automation, members can create insurance pools for various risks and collectively assess claims based on submitted evidence.

## Key Features

### Decentralized Insurance Pools
- Create custom insurance pools with configurable parameters
- Set minimum stake requirements and maximum coverage limits
- Transparent pool statistics and member tracking
- Active/inactive pool status management

### Community-Driven Claims Assessment
- Democratic voting system weighted by stake amount
- 51% quorum requirement ensures broad consensus
- 1-day voting period (~144 blocks) for claim evaluation
- Evidence-based claims with URI documentation
- Four claim states: Pending, Approved, Rejected, and Paid

### Flexible Membership
- Join pools by staking STX tokens
- Increase stake to boost coverage limits
- Leave pools and withdraw stakes when needed
- Coverage up to 5x stake amount (configurable per pool)

### Built-in Safety Mechanisms
- 30-day cooldown period between claims
- Protocol-level emergency pause functionality
- Automated claim resolution and payouts
- 2% protocol fee on stakes

## Protocol Architecture

### Insurance Pools
Insurance pools are the foundation of the Sigil protocol. Each pool represents a community of members who collectively share risk. Pool creators define:

- **Name and Description**: Clear identification of the pool's purpose
- **Minimum Stake**: Entry requirement for new members
- **Maximum Coverage**: Cap on individual claim amounts
- **Total Staked**: Aggregate funds available for claims

### Membership Model
Members join pools by staking STX tokens, which serve dual purposes:
1. **Coverage Basis**: Determines the maximum claim amount (up to 5x stake)
2. **Voting Power**: Stake amount equals voting weight in claim assessments

### Claims Process

**Submission**: Members submit claims with:
- Requested amount (within coverage limits)
- Evidence URI (IPFS, Arweave, or web link)
- Detailed description of the incident

**Voting Period**: For ~1 day, pool members vote:
- Cannot vote on own claims
- One vote per member per claim
- Voting power equals stake amount

**Resolution**: After voting closes:
- Quorum check (51% of total pool stake must vote)
- Majority approval required (votes-for > votes-against)
- Automatic payout if approved
- Cooldown period activated for claimant

## Smart Contract Functions

### Pool Management

**create-pool**
```clarity
(create-pool 
  (name (string-ascii 50))
  (description (string-ascii 200))
  (min-stake uint)
  (max-coverage uint))
```
Creates a new insurance pool with specified parameters.

**join-pool**
```clarity
(join-pool (pool-id uint) (stake-amount uint))
```
Join an existing pool by staking STX tokens.

**increase-stake**
```clarity
(increase-stake (pool-id uint) (additional-stake uint))
```
Add more stake to increase coverage limits.

**leave-pool**
```clarity
(leave-pool (pool-id uint))
```
Exit the pool and withdraw your stake.

### Claims Management

**submit-claim**
```clarity
(submit-claim 
  (pool-id uint)
  (amount uint)
  (evidence-uri (string-ascii 256))
  (description (string-ascii 500)))
```
Submit a new insurance claim with supporting evidence.

**vote-on-claim**
```clarity
(vote-on-claim (claim-id uint) (approve bool))
```
Cast your vote on a pending claim (true for approve, false for reject).

**resolve-claim**
```clarity
(resolve-claim (claim-id uint))
```
Finalize a claim after the voting period ends. Anyone can call this function.

### Read-Only Functions

**get-pool**
```clarity
(get-pool (pool-id uint))
```
Retrieve complete pool information.

**get-member**
```clarity
(get-member (pool-id uint) (member principal))
```
Get membership details for a specific member.

**get-claim**
```clarity
(get-claim (claim-id uint))
```
Fetch full claim details including vote counts.

**get-vote**
```clarity
(get-vote (claim-id uint) (voter principal))
```
Check how a specific member voted on a claim.

**can-submit-claim**
```clarity
(can-submit-claim (pool-id uint) (member principal))
```
Verify if a member is eligible to submit a new claim.

**get-member-voting-power**
```clarity
(get-member-voting-power (pool-id uint) (member principal))
```
Calculate a member's voting weight in a pool.

**get-contract-stats**
```clarity
(get-contract-stats)
```
Get global protocol statistics.

## Economic Model

### Protocol Fees
A 2% fee is collected on all stakes (initial and increases). These fees:
- Sustain protocol development and maintenance
- Are withdrawable by the contract owner
- Do not apply to claims payouts or stake withdrawals

### Coverage Calculation
```
Coverage Amount = min(Stake × 5, Pool Max Coverage)
```
Members receive up to 5 times their stake as coverage, capped by the pool's maximum.

### Voting Power
```
Voting Power = Member Stake Amount
```
Democratic but stake-weighted ensures those with more skin in the game have proportional influence.

## Use Cases

### Freelancer Income Protection
Freelancers pool resources to protect against client payment defaults or contract cancellations.

### Event Insurance
Community organizers create pools to cover weather-related cancellations or venue issues.

### Equipment Coverage
Photographers, videographers, or other professionals insure expensive equipment against theft or damage.

### Travel Insurance
Groups traveling together create pools for trip cancellations, medical emergencies, or lost luggage.

### Smart Contract Bug Bounties
DeFi protocols create pools to compensate users affected by smart contract vulnerabilities.

## Security Considerations

### Cooldown Mechanism
The 30-day cooldown between claims prevents:
- Rapid repeated claims from draining pools
- Gaming the system through frequent small claims
- Member behavior that undermines pool sustainability

### Quorum Requirements
The 51% voting quorum ensures:
- Claims aren't approved by a small minority
- Broad community consensus on payouts
- Active participation from pool members

### Emergency Controls
The contract owner can pause all operations in case of:
- Discovery of critical vulnerabilities
- Coordinated attacks or exploits
- Required protocol upgrades

### Evidence-Based Claims
Requiring evidence URIs promotes:
- Transparent claim assessment
- Accountability for claim submissions
- Informed voting by pool members

## Getting Started

### Deploying the Contract

1. Compile the Clarity smart contract
2. Deploy to Stacks testnet or mainnet
3. Note the contract address for interaction

### Creating Your First Pool

1. Call `create-pool` with your desired parameters
2. Receive a unique `pool-id` for your pool
3. Share the pool-id with potential members
4. Members can now join by calling `join-pool`

### Submitting and Voting on Claims

1. Eligible members call `submit-claim` with evidence
2. Pool members vote using `vote-on-claim` during the voting period
3. After 144 blocks, anyone can call `resolve-claim`
4. If approved and quorum met, payout occurs automatically

## Development Roadmap

### Phase 1: Core Protocol
- ✅ Pool creation and management
- ✅ Membership and staking
- ✅ Claims submission and voting
- ✅ Automated resolution and payouts

### Phase 2: Enhanced Features
- Multi-token support (SIP-010 fungible tokens)
- Delegated voting mechanisms
- Pool governance and parameter updates
- Reputation system for members

### Phase 3: Ecosystem Growth
- Web interface for pool management
- Mobile application
- Analytics dashboard
- Integration with other DeFi protocols

### Phase 4: Advanced Mechanisms
- Actuarial data integration
- Risk-based premium adjustments
- Reinsurance pools
- Cross-chain compatibility

