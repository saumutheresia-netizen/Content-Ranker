# Content Curation Smart Contract

A decentralized platform for content curation built on Stacks blockchain, featuring community-driven voting, reputation systems, and automated reward distribution.

## Overview

This smart contract implements a comprehensive content curation system where users can submit content, vote on submissions, and earn rewards based on community consensus. The platform includes reputation tracking, curator assignments, and category-based content organization.

## Features

### Core Functionality
- **Content Submission**: Users can submit content with metadata including title, description, IPFS hash, category, and tags
- **Community Voting**: Weighted voting system based on user reputation
- **Automated Curation**: Content approval/rejection based on voting outcomes
- **Reward Distribution**: Automatic distribution of rewards to authors, curators, and voters
- **Reputation System**: Dynamic reputation scoring based on user activity and content quality
- **Content Flagging**: Moderation system for inappropriate content

### Advanced Features
- **Category Management**: Pre-defined content categories with adjustable weights
- **Curator System**: Experienced users can be assigned as content curators
- **User Preferences**: Customizable content filtering based on categories and reputation
- **Tag System**: Content tagging for improved discoverability
- **Balance Management**: Internal token system for reward distribution

## Contract Architecture

### Constants
- `VOTING-PERIOD`: 144 blocks (~1 day)
- `MIN-CURATOR-REPUTATION`: 10
- `SUBMISSION-FEE`: 1,000,000 microSTX (1 STX)
- `CURATOR-REWARD-PERCENTAGE`: 20%
- `AUTHOR-REWARD-PERCENTAGE`: 60%
- `VOTER-REWARD-PERCENTAGE`: 20%

### Content Status
- `STATUS-PENDING` (0): Under review
- `STATUS-APPROVED` (1): Approved by community
- `STATUS-REJECTED` (2): Rejected by community
- `STATUS-FLAGGED` (3): Flagged for moderation

### Data Structures

#### Content Map
```clarity
{
    author: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    content-hash: (string-ascii 64),
    category: (string-ascii 50),
    created-at: uint,
    voting-ends-at: uint,
    status: uint,
    upvotes: uint,
    downvotes: uint,
    total-rewards: uint,
    curator: (optional principal)
}
```

#### Vote Map
```clarity
{
    vote: bool,
    weight: uint,
    timestamp: uint
}
```

## Public Functions

### Content Management

#### `submit-content`
Submit new content for curation.
```clarity
(submit-content 
    (title (string-ascii 100))
    (description (string-ascii 500))
    (content-hash (string-ascii 64))
    (category (string-ascii 50))
    (tags (list 10 (string-ascii 20))))
```
- **Fee**: 1 STX submission fee
- **Returns**: Content ID on success
- **Validation**: Title, description, content hash, category, and tags are validated

#### `vote-on-content`
Vote on pending content (upvote = true, downvote = false).
```clarity
(vote-on-content (content-id uint) (vote bool))
```
- **Requirements**: Content must be pending and within voting period
- **Weight**: Based on voter's reputation score
- **Restriction**: One vote per user per content

#### `finalize-content`
Finalize content status after voting period ends.
```clarity
(finalize-content (content-id uint))
```
- **Trigger**: Can be called after voting period expires
- **Action**: Approves or rejects content based on vote tally
- **Rewards**: Distributes rewards if content is approved

### Curation Management

#### `assign-curator`
Assign a curator to content (admin or authorized curator only).
```clarity
(assign-curator (content-id uint) (curator principal))
```
- **Authorization**: Contract owner or authorized curator
- **Requirements**: Curator must have minimum reputation

#### `flag-content`
Flag inappropriate content for review.
```clarity
(flag-content (content-id uint) (reason (string-ascii 200)))
```
- **Authorization**: Contract owner or authorized curator
- **Effect**: Sets content status to flagged and penalizes author

### User Management

#### `set-user-preferences`
Set user content preferences.
```clarity
(set-user-preferences 
    (categories (list 10 (string-ascii 50)))
    (min-reputation uint))
```

#### `withdraw-balance`
Withdraw earned rewards.
```clarity
(withdraw-balance (amount uint))
```
- **Validation**: User must have sufficient balance

### Administrative Functions

#### `update-category-weight`
Update weight for content categories (owner only).
```clarity
(update-category-weight (category (string-ascii 50)) (weight uint))
```

#### `update-platform-fee`
Update platform fee percentage (owner only).
```clarity
(update-platform-fee (new-fee-percentage uint))
```

#### `add-approved-category`
Add new approved content category (owner only).
```clarity
(add-approved-category (category (string-ascii 50)))
```

## Read-Only Functions

### Content Queries
- `get-content(content-id)`: Get content details
- `get-content-tags(content-id)`: Get content tags
- `get-content-score(content-id)`: Get calculated content score
- `is-content-status(content-id, status)`: Check content status

### User Queries
- `get-reputation(user)`: Get user reputation
- `get-balance(user)`: Get user token balance
- `get-user-preferences(user)`: Get user preferences
- `can-user-vote(content-id, user)`: Check if user can vote

### System Queries
- `get-vote(content-id, voter)`: Get vote information
- `get-category-weight(category)`: Get category weight
- `get-curator-assignments(curator)`: Get curator's assignments
- `get-current-content-id()`: Get latest content ID
- `get-rewards-pool()`: Get total rewards pool
- `get-approved-categories()`: Get all approved categories

## Reputation System

### Reputation Changes
- **Content Submission**: +1 reputation
- **Voting Participation**: +1 reputation
- **Content Approval**: +10 reputation (author), +5 reputation (curator)
- **Content Flagged**: -5 reputation (author)

### Vote Weighting
- Reputation >= 100: 10x weight
- Reputation >= 50: 5x weight
- Reputation >= 20: 3x weight
- Default: 1x weight

## Reward Distribution

When content is approved, rewards are distributed as follows:
- **60%** to content author
- **20%** to assigned curator (if any)
- **20%** to voter reward pool

Reward calculation is based on:
- Net positive votes (upvotes - downvotes)
- Category weight multiplier
- Base reward of 1000 tokens per point

## Approved Categories

Default categories with weights:
- Technology (100)
- Science (100)
- Education (100)
- Health (95)
- News (90)
- Business (85)
- Art (80)
- Politics (75)
- Sports (70)
- Entertainment (60)

## Error Codes

- `u400`: Invalid amount/input
- `u401`: Not authorized
- `u402`: Insufficient balance
- `u403`: Invalid curator
- `u404`: Content not found
- `u409`: Already voted
- `u410`: Content already exists
- `u411`: Voting period ended
- `u412`: Content not active
- `u413`: Invalid input
- `u414`: Empty string
- `u415`: Invalid category

## Security Features

### Input Validation
- All string inputs are validated for length and emptiness
- Numerical inputs are bounded and validated
- Category validation against approved list
- Content hash format validation

### Access Control
- Admin functions restricted to contract owner
- Curator functions require minimum reputation
- Vote restrictions prevent duplicate voting
- Time-based voting period enforcement

### Economic Security
- Submission fees prevent spam
- Reputation-based vote weighting
- Balanced reward distribution
- Platform fee mechanism