# LootVault

An on-chain in-game asset ownership protocol built on the Stacks blockchain using the Clarity smart contract language. LootVault enables cross-platform item transfers, cryptographic rarity verification, and atomic player-to-player trade settlement with a built-in STX marketplace.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Contract Architecture](#contract-architecture)
  - [Constants](#constants)
  - [Data Structures](#data-structures)
- [Contract Functions](#contract-functions)
  - [Read-Only Functions](#read-only-functions)
  - [Platform Management](#platform-management)
  - [Item Minting](#item-minting)
  - [Item Management](#item-management)
  - [STX Marketplace](#stx-marketplace)
  - [Player-to-Player Trade Settlement](#player-to-player-trade-settlement)
  - [Rarity Verification and Upgrades](#rarity-verification-and-upgrades)
  - [Admin and Treasury](#admin-and-treasury)
- [Error Codes](#error-codes)
- [Protocol Fee](#protocol-fee)
- [Installation](#installation)
- [Deployment](#deployment)
- [Security Considerations](#security-considerations)

---

## Overview

LootVault is a permissioned asset registry that allows game studios and platform operators to mint verifiable in-game items on-chain. Players can hold, lock, transfer, list, and trade items with other players. Each item carries a cryptographic hash fingerprint supplied by the originating platform, enabling authenticity verification independent of any off-chain database. Trades are settled atomically on-chain with optional STX sweeteners held in contract escrow until acceptance or cancellation.

---

## Features

- **Platform registry** — Any principal can register a gaming platform; the contract owner controls platform activation.
- **Authorized minting** — Platform operators delegate minting rights to specific principals without surrendering operator control.
- **Item fingerprinting** — Every item stores a 32-byte hash supplied by the platform for off-chain authenticity verification.
- **Rarity tiers** — Five tiers (Common through Legendary) enforced on-chain; rarity can only ever increase through platform-attested upgrades.
- **Item locking** — Owners or platform operators can lock items to prevent trading and transfers, enabling dispute resolution workflows.
- **Cross-platform transfers** — Platform operators can migrate items between registered platforms with an updated hash reflecting the new context.
- **STX marketplace** — Direct item listings with automatic 2.5% protocol fee deduction and immediate settlement.
- **Trade escrow** — Item-for-item trades with optional STX top-up and STX ask, held in escrow until acceptance, cancellation, or expiry.
- **Trade expiry** — Pending trades automatically expire after approximately seven days; anyone can trigger the expiry call to unlock items and refund escrowed STX.
- **Treasury management** — Accumulated protocol fees are held in the contract and withdrawable by the contract owner to any recipient.
- **Emergency burn** — Platform operators can permanently destroy items to address duplication exploits or policy violations.

---

## Contract Architecture

### Constants

| Constant | Value | Description |
|---|---|---|
| `RARITY-COMMON` | `u1` | Common rarity tier |
| `RARITY-UNCOMMON` | `u2` | Uncommon rarity tier |
| `RARITY-RARE` | `u3` | Rare rarity tier |
| `RARITY-EPIC` | `u4` | Epic rarity tier |
| `RARITY-LEGENDARY` | `u5` | Legendary rarity tier |
| `TRADE-PENDING` | `u1` | Trade awaiting counterparty acceptance |
| `TRADE-ACCEPTED` | `u2` | Trade settled successfully |
| `TRADE-CANCELLED` | `u3` | Trade cancelled by a participant |
| `TRADE-EXPIRED` | `u4` | Trade expired past its deadline |
| `PROTOCOL-FEE-BPS` | `u250` | Marketplace fee in basis points (2.5%) |
| `TRADE-EXPIRY-BLOCKS` | `u1008` | Approximately seven days at ten minutes per block |
| `MAX-ITEMS-PER-PLAYER` | `u500` | Maximum items any single player can hold |

### Data Structures

| Map / Var | Key | Purpose |
|---|---|---|
| `platforms` | `platform-id` | Platform name, operator, active flag, item count, creation block |
| `platform-by-operator` | `operator` | Reverse lookup from operator principal to platform ID |
| `items` | `item-id` | Full item metadata including owner, rarity, lock status, price, and transfer history |
| `item-hashes` | `item-id` | 32-byte platform-supplied authenticity hash |
| `player-item-count` | `player` | Total items held by a player |
| `player-items` | `player, index` | Ordered index of items held by a player |
| `item-player-index` | `item-id` | Reverse lookup from item to its index slot in the owner's inventory |
| `trades` | `trade-id` | Full trade record including participants, items, STX amounts, status, and timing |
| `listings` | `item-id` | Active STX sale listings (seller, price, listed block) |
| `platform-minters` | `platform-id, minter` | Authorization flag for delegated minters |
| `next-item-id` | — | Monotonically increasing item ID counter |
| `next-trade-id` | — | Monotonically increasing trade ID counter |
| `next-platform-id` | — | Monotonically increasing platform ID counter |
| `total-items` | — | Running count of all live items |
| `total-trades` | — | Running count of all trades ever initiated |
| `treasury-balance` | — | Accumulated protocol fees held in contract |

---

## Contract Functions

### Read-Only Functions

#### `get-item`
```
(get-item (item-id uint))
```
Returns the full metadata map for the given item ID, or `none` if the item does not exist.

---

#### `get-item-hash`
```
(get-item-hash (item-id uint))
```
Returns the 32-byte authenticity hash associated with the item, or `none` if not found.

---

#### `get-trade`
```
(get-trade (trade-id uint))
```
Returns the full trade record for the given trade ID, or `none` if not found.

---

#### `get-platform`
```
(get-platform (platform-id uint))
```
Returns platform metadata for the given platform ID, or `none` if not found.

---

#### `get-listing`
```
(get-listing (item-id uint))
```
Returns the active STX sale listing for the given item, or `none` if the item is not listed.

---

#### `get-player-item-count`
```
(get-player-item-count (player principal))
```
Returns the number of items currently held by the given player. Returns `u0` if the player has no items.

---

#### `get-player-item-at`
```
(get-player-item-at (player principal) (index uint))
```
Returns the item ID stored at the given index in the player's inventory, or `none` if the index is out of range.

---

#### `get-next-item-id`
```
(get-next-item-id)
```
Returns the next item ID that will be assigned on the next mint.

---

#### `get-next-trade-id`
```
(get-next-trade-id)
```
Returns the next trade ID that will be assigned on the next trade initiation.

---

#### `get-total-items`
```
(get-total-items)
```
Returns the current total number of live items registered in the contract.

---

#### `get-total-trades`
```
(get-total-trades)
```
Returns the cumulative total number of trades ever initiated.

---

#### `get-treasury-balance`
```
(get-treasury-balance)
```
Returns the amount of STX currently held in the protocol treasury from accumulated fees.

---

#### `is-platform-minter`
```
(is-platform-minter (platform-id uint) (minter principal))
```
Returns `true` if the given principal is an authorized minter for the specified platform, otherwise `false`.

---

#### `get-rarity-name`
```
(get-rarity-name (rarity uint))
```
Returns the human-readable string for a rarity tier (`"Common"`, `"Uncommon"`, `"Rare"`, `"Epic"`, `"Legendary"`, or `"Unknown"`).

---

#### `verify-item-authenticity`
```
(verify-item-authenticity (item-id uint) (expected-hash (buff 32)))
```
Compares the stored item hash against a supplied expected hash. Returns `(ok true)` if they match, `(ok false)` if they differ, or `ERR-ITEM-NOT-FOUND` if the item does not exist.

---

#### `is-trade-active`
```
(is-trade-active (trade-id uint))
```
Returns `true` if the trade is in `TRADE-PENDING` status and has not yet passed its expiry block. Returns `false` for non-existent or completed trades.

---

#### `get-protocol-fee`
```
(get-protocol-fee (amount uint))
```
Calculates and returns the protocol fee (2.5%) for a given STX amount.

---

### Platform Management

#### `register-platform`
```
(register-platform (name (string-ascii 64)))
```
Registers a new gaming platform with the caller as its operator. Each principal may only operate one platform. Returns `(ok platform-id)` on success.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `name` | `string-ascii 64` | Display name for the platform; must be non-empty |

**Errors:** `ERR-INVALID-NAME`, `ERR-PLATFORM-EXISTS`

---

#### `set-platform-active`
```
(set-platform-active (platform-id uint) (active bool))
```
Activates or deactivates a platform. Only callable by the contract owner. Inactive platforms cannot have new items minted on them.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `platform-id` | `uint` | The platform to update |
| `active` | `bool` | `true` to activate, `false` to deactivate |

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-PLATFORM-NOT-FOUND`

---

#### `set-platform-minter`
```
(set-platform-minter (platform-id uint) (minter principal) (authorized bool))
```
Grants or revokes minting authorization for a given principal on a specific platform. Only callable by the platform operator.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `platform-id` | `uint` | The platform to configure |
| `minter` | `principal` | The principal to authorize or deauthorize |
| `authorized` | `bool` | `true` to grant minting rights, `false` to revoke |

**Errors:** `ERR-NOT-AUTHORIZED`

---

### Item Minting

#### `mint-item`
```
(mint-item
  (name        (string-ascii 64))
  (description (string-ascii 256))
  (recipient   principal)
  (platform-id uint)
  (rarity      uint)
  (tradeable   bool)
  (item-hash   (buff 32))
)
```
Mints a new in-game item and assigns it to the recipient. The caller must be the platform operator or an authorized minter for the specified platform. Returns `(ok item-id)` on success.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `name` | `string-ascii 64` | Item name; must be non-empty |
| `description` | `string-ascii 256` | Item description |
| `recipient` | `principal` | Player who will receive the item |
| `platform-id` | `uint` | Platform under which the item is registered |
| `rarity` | `uint` | Rarity tier (`u1` through `u5`) |
| `tradeable` | `bool` | Whether the item can be traded or transferred |
| `item-hash` | `buff 32` | 32-byte fingerprint of the item's canonical off-chain representation |

**Errors:** `ERR-INVALID-NAME`, `ERR-INVALID-RARITY`, `ERR-NOT-AUTHORIZED`, `ERR-MAX-ITEMS-REACHED`, `ERR-PLATFORM-NOT-FOUND`, `ERR-PLATFORM-INACTIVE`

---

### Item Management

#### `lock-item`
```
(lock-item (item-id uint))
```
Locks an item, preventing it from being traded or transferred. Only callable by the item owner. An already-locked item cannot be locked again.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `item-id` | `uint` | The item to lock |

**Errors:** `ERR-ITEM-NOT-FOUND`, `ERR-NOT-ITEM-OWNER`, `ERR-ITEM-LOCKED`

---

#### `unlock-item`
```
(unlock-item (item-id uint))
```
Unlocks an item, allowing it to be traded or transferred again. Only callable by the item owner on a currently locked item.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `item-id` | `uint` | The item to unlock |

**Errors:** `ERR-ITEM-NOT-FOUND`, `ERR-NOT-ITEM-OWNER`, `ERR-ITEM-NOT-LOCKED`

---

#### `platform-lock-item`
```
(platform-lock-item (item-id uint) (locked bool))
```
Allows the platform operator to lock or unlock an item for administrative purposes such as dispute resolution. Overrides owner preferences.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `item-id` | `uint` | The item to modify |
| `locked` | `bool` | `true` to lock, `false` to unlock |

**Errors:** `ERR-ITEM-NOT-FOUND`, `ERR-NOT-AUTHORIZED`

---

#### `set-item-tradeable`
```
(set-item-tradeable (item-id uint) (tradeable bool))
```
Updates the tradeable flag on an item. Callable by the item owner or the platform operator.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `item-id` | `uint` | The item to update |
| `tradeable` | `bool` | `true` to enable trading, `false` to disable |

**Errors:** `ERR-ITEM-NOT-FOUND`, `ERR-NOT-AUTHORIZED`

---

#### `transfer-item`
```
(transfer-item (item-id uint) (recipient principal))
```
Transfers an item directly to another player with no payment. The item must be unlocked and tradeable. Any active marketplace listing is automatically removed.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `item-id` | `uint` | The item to transfer |
| `recipient` | `principal` | The player who will receive the item |

**Errors:** `ERR-ITEM-NOT-FOUND`, `ERR-NOT-ITEM-OWNER`, `ERR-ITEM-LOCKED`, `ERR-ITEM-NOT-TRADEABLE`, `ERR-SELF-TRADE`, `ERR-MAX-ITEMS-REACHED`

---

#### `cross-platform-transfer`
```
(cross-platform-transfer
  (item-id         uint)
  (from            principal)
  (to              principal)
  (new-platform-id uint)
  (new-hash        (buff 32))
)
```
Migrates an item from its current platform to a different registered platform. Callable only by the source platform operator. Updates the item's authenticity hash to reflect the destination platform's representation.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `item-id` | `uint` | The item to migrate |
| `from` | `principal` | Current owner (must match on-chain ownership) |
| `to` | `principal` | Recipient on the destination platform |
| `new-platform-id` | `uint` | Target platform ID |
| `new-hash` | `buff 32` | Updated 32-byte hash for the item in the new platform context |

**Errors:** `ERR-ITEM-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-NOT-ITEM-OWNER`, `ERR-ITEM-LOCKED`, `ERR-ITEM-NOT-TRADEABLE`, `ERR-SELF-TRADE`, `ERR-MAX-ITEMS-REACHED`, `ERR-PLATFORM-NOT-FOUND`, `ERR-PLATFORM-INACTIVE`

---

### STX Marketplace

#### `list-item-for-sale`
```
(list-item-for-sale (item-id uint) (price uint))
```
Creates a public STX sale listing for an item. The price must be greater than zero. The item must be owned by the caller, unlocked, and tradeable.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `item-id` | `uint` | The item to list |
| `price` | `uint` | Sale price in microSTX |

**Errors:** `ERR-ITEM-NOT-FOUND`, `ERR-NOT-ITEM-OWNER`, `ERR-ITEM-LOCKED`, `ERR-ITEM-NOT-TRADEABLE`, `ERR-INVALID-PRICE`

---

#### `delist-item`
```
(delist-item (item-id uint))
```
Removes an active sale listing for an item. Only callable by the item owner.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `item-id` | `uint` | The item to delist |

**Errors:** `ERR-ITEM-NOT-FOUND`, `ERR-NOT-ITEM-OWNER`

---

#### `buy-item`
```
(buy-item (item-id uint))
```
Purchases a listed item. The caller sends the full listing price; the protocol fee (2.5%) is retained in the contract treasury and the remainder is transferred to the seller. Ownership transfers atomically.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `item-id` | `uint` | The item to purchase |

**Errors:** `ERR-ITEM-NOT-FOUND`, `ERR-SELF-TRADE`, `ERR-MAX-ITEMS-REACHED`

---

### Player-to-Player Trade Settlement

#### `initiate-trade`
```
(initiate-trade
  (offered-item-id uint)
  (wanted-item-id  uint)
  (counterparty    principal)
  (stx-top-up      uint)
  (stx-ask         uint)
)
```
Creates a pending trade offer between two players. Both items are locked for the duration of the trade window. If a non-zero `stx-top-up` is provided, that amount of STX is transferred from the initiator into contract escrow immediately. Returns `(ok trade-id)` on success.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `offered-item-id` | `uint` | Item the initiator is offering |
| `wanted-item-id` | `uint` | Item the initiator wants from the counterparty |
| `counterparty` | `principal` | The player who must accept the trade |
| `stx-top-up` | `uint` | Additional STX the initiator includes to sweeten the deal (held in escrow); `u0` for no top-up |
| `stx-ask` | `uint` | STX amount the initiator requires the counterparty to include on acceptance; `u0` for no ask |

**Errors:** `ERR-SELF-TRADE`, `ERR-ITEM-NOT-FOUND`, `ERR-NOT-ITEM-OWNER`, `ERR-ITEM-LOCKED`, `ERR-ITEM-NOT-TRADEABLE`, `ERR-WRONG-RECIPIENT`

---

#### `accept-trade`
```
(accept-trade (trade-id uint))
```
Accepts a pending trade offer. Only callable by the designated counterparty before the trade expires. If a non-zero `stx-ask` was set, the counterparty must cover that amount. Items are swapped atomically and any escrowed STX is distributed to the appropriate parties.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `trade-id` | `uint` | The trade to accept |

**Errors:** `ERR-TRADE-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-TRADE-NOT-PENDING`, `ERR-TRADE-EXPIRED`

---

#### `cancel-trade`
```
(cancel-trade (trade-id uint))
```
Cancels a pending trade. Callable by either the initiator or the counterparty. Both items are unlocked and any escrowed STX top-up is refunded to the initiator.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `trade-id` | `uint` | The trade to cancel |

**Errors:** `ERR-TRADE-NOT-FOUND`, `ERR-TRADE-NOT-PENDING`, `ERR-NOT-AUTHORIZED`

---

#### `expire-trade`
```
(expire-trade (trade-id uint))
```
Marks a trade as expired once its deadline has passed. Callable by any principal. Both items are unlocked and any escrowed STX top-up is refunded to the initiator. This function exists to allow third parties to clean up abandoned trades and release locked items.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `trade-id` | `uint` | The trade to expire |

**Errors:** `ERR-TRADE-NOT-FOUND`, `ERR-TRADE-NOT-PENDING`

---

### Rarity Verification and Upgrades

#### `attest-rarity-upgrade`
```
(attest-rarity-upgrade
  (item-id    uint)
  (new-rarity uint)
  (new-hash   (buff 32))
)
```
Upgrades an item's rarity tier. Only callable by the platform operator. Rarity can only increase; downgrading is not permitted. The item's authenticity hash is updated to reflect the upgraded state.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `item-id` | `uint` | The item to upgrade |
| `new-rarity` | `uint` | Target rarity tier; must be higher than the current value |
| `new-hash` | `buff 32` | Updated 32-byte hash reflecting the upgraded item state |

**Errors:** `ERR-ITEM-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-INVALID-RARITY`

---

### Admin and Treasury

#### `withdraw-treasury`
```
(withdraw-treasury (amount uint) (recipient principal))
```
Transfers accumulated protocol fees from the contract treasury to the specified recipient. Only callable by the contract owner. The amount must not exceed the current treasury balance.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `amount` | `uint` | Amount of microSTX to withdraw |
| `recipient` | `principal` | Destination principal for the funds |

**Errors:** `ERR-NOT-AUTHORIZED`, `ERR-INSUFFICIENT-FUNDS`

---

#### `burn-item`
```
(burn-item (item-id uint))
```
Permanently destroys an item. Only callable by the platform operator. Removes the item from all maps, removes it from the owner's inventory, and decrements the global item count. Use with caution; this action is irreversible.

**Parameters**
| Name | Type | Description |
|---|---|---|
| `item-id` | `uint` | The item to destroy |

**Errors:** `ERR-ITEM-NOT-FOUND`, `ERR-NOT-AUTHORIZED`

---

## Error Codes

| Code | Constant | Description |
|---|---|---|
| `u100` | `ERR-NOT-AUTHORIZED` | Caller lacks the required role |
| `u101` | `ERR-ITEM-NOT-FOUND` | No item exists with the given ID |
| `u102` | `ERR-ITEM-ALREADY-EXISTS` | Item ID already registered (reserved) |
| `u103` | `ERR-NOT-ITEM-OWNER` | Caller does not own the item |
| `u104` | `ERR-ITEM-LOCKED` | Item is locked and cannot be traded or transferred |
| `u105` | `ERR-ITEM-NOT-LOCKED` | Item is not locked; unlock operation is invalid |
| `u106` | `ERR-TRADE-NOT-FOUND` | No trade exists with the given ID |
| `u107` | `ERR-TRADE-ALREADY-EXISTS` | Trade ID collision (reserved) |
| `u108` | `ERR-TRADE-EXPIRED` | Trade deadline has passed |
| `u109` | `ERR-TRADE-NOT-PENDING` | Trade is not in a pending state |
| `u110` | `ERR-INVALID-RARITY` | Rarity value is out of range or is a downgrade |
| `u111` | `ERR-PLATFORM-NOT-FOUND` | No platform exists with the given ID |
| `u112` | `ERR-PLATFORM-EXISTS` | Caller already operates a platform |
| `u113` | `ERR-INSUFFICIENT-FUNDS` | Treasury does not hold enough STX |
| `u114` | `ERR-INVALID-PRICE` | Listing price must be greater than zero |
| `u115` | `ERR-SELF-TRADE` | Caller and recipient or counterparty are the same principal |
| `u116` | `ERR-ITEM-NOT-TRADEABLE` | Item's tradeable flag is set to false |
| `u117` | `ERR-MAX-ITEMS-REACHED` | Recipient already holds the maximum of 500 items |
| `u118` | `ERR-INVALID-NAME` | Name or description is empty |
| `u119` | `ERR-PLATFORM-INACTIVE` | Platform has been deactivated by the contract owner |
| `u120` | `ERR-WRONG-RECIPIENT` | Counterparty does not own the wanted item |

---

## Protocol Fee

Marketplace sales via `buy-item` incur a 2.5% protocol fee deducted from the sale price before the seller receives their payout. The fee accumulates in the contract's internal treasury and is withdrawable by the contract owner at any time using `withdraw-treasury`.

**Example**

A 1,000,000 microSTX listing results in:
- Protocol fee: 25,000 microSTX (sent to contract treasury)
- Seller payout: 975,000 microSTX

Player-to-player item-for-item trades settled via `accept-trade` do not incur a protocol fee. Only direct STX marketplace purchases are subject to the fee.

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) version 2.0 or later
- [Node.js](https://nodejs.org/) version 18 or later (for Clarinet's JavaScript test runner)
- [Git](https://git-scm.com/)

### Install Clarinet

**macOS (Homebrew)**
```
brew install clarinet
```

**Linux / macOS (direct binary)**
```
curl -fsSL https://github.com/hirosystems/clarinet/releases/latest/download/clarinet-linux-x64-glibc.tar.gz | tar xz
sudo mv clarinet /usr/local/bin
```

**Windows**

Download the installer from the [Clarinet releases page](https://github.com/hirosystems/clarinet/releases).

**Verify installation**
```
clarinet --version
```

### Clone and set up the project

```
git clone https://github.com/your-org/lootvault.git
cd lootvault
```

If starting from scratch, initialize a new Clarinet project and add the contract:

```
clarinet new lootvault
cd lootvault
```

Place `lootvault.clar` inside the `contracts/` directory, then register it in `Clarinet.toml`:

```toml
[contracts.lootvault]
path = "contracts/lootvault.clar"
clarity_version = 3
epoch = "3.0"
```

### Check the contract

```
clarinet check
```

Clarinet will parse and type-check the contract, reporting any syntax or type errors.

### Run tests

```
clarinet test
```

To run tests with a coverage report:

```
clarinet test --coverage
```

### Open the REPL

```
clarinet console
```

The REPL starts a local simulated chain. You can call contract functions interactively:

```clarity
(contract-call? .lootvault register-platform "MyGame")
(contract-call? .lootvault mint-item "Dragon Sword" "A legendary blade" tx-sender u1 u5 true 0x000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f)
```

---

## Deployment

### Testnet deployment

1. Ensure you have a Stacks testnet wallet. You can generate a new key pair using the Hiro Wallet or the Stacks CLI:
   ```
   npx @stacks/cli make-keychain -t
   ```

2. Fund the testnet address using the [Stacks Testnet Faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

3. Configure your network settings in `settings/Testnet.toml`:
   ```toml
   [network]
   name = "testnet"

   [accounts.deployer]
   mnemonic = "your twenty four word mnemonic phrase here"
   ```

4. Deploy to testnet:
   ```
   clarinet deployments apply --testnet
   ```

5. Confirm the deployment by looking up the contract address in the [Hiro Explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet deployment

1. Ensure the deployer account is funded with sufficient STX to cover transaction fees.

2. Configure `settings/Mainnet.toml`:
   ```toml
   [network]
   name = "mainnet"

   [accounts.deployer]
   mnemonic = "your twenty four word mnemonic phrase here"
   ```

3. Generate a deployment plan and review it before broadcasting:
   ```
   clarinet deployments generate --mainnet --low-cost
   ```

4. Apply the deployment:
   ```
   clarinet deployments apply --mainnet
   ```

5. Save the deployed contract address. The contract owner is permanently set to the `tx-sender` at deployment time; losing access to this key means losing the ability to manage platform activation and withdraw treasury funds.

### Post-deployment setup

After deployment, the contract owner should complete the following steps before onboarding platforms or players:

1. Have each game studio call `register-platform` to create their platform record.
2. Call `set-platform-active` with `true` to activate each platform after verifying the operator.
3. Platform operators should call `set-platform-minter` to delegate minting to their backend signing keys if needed.
4. Platform operators can then begin minting items for players using `mint-item`.

---

## Security Considerations

- **Contract owner key**: The deployer's private key controls platform activation and treasury withdrawals. Store it securely and consider a multi-sig setup for production deployments.
- **Item locking during trades**: Items involved in a pending trade are locked on-chain. If a trade is neither accepted nor cancelled, the counterparty or any third party must call `expire-trade` after the expiry window to unlock the items and refund escrowed STX.
- **Rarity is immutable downward**: Once a rarity upgrade is attested, it cannot be reversed. Platform operators should validate upgrade conditions off-chain before calling `attest-rarity-upgrade`.
- **Cross-platform transfers**: Only the source platform operator can initiate cross-platform moves. Ensure proper off-chain coordination between platform operators before calling `cross-platform-transfer`.
- **Emergency burn**: The `burn-item` function is irreversible. Platform operators should use it only as a last resort for confirmed exploit scenarios.
- **Player inventory cap**: Each player is capped at 500 items. Airdrop or batch mint workflows must check inventory capacity before attempting to mint.
- **Hash supply**: The 32-byte `item-hash` is treated as opaque by the contract. Platforms are responsible for defining a consistent hashing scheme for their item representations and keeping hash preimages off-chain.