;; LootVault - In-game asset ownership protocol
;; Cross-platform item transfers, rarity verification, and player-to-player trade settlement

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED        (err u100))
(define-constant ERR-ITEM-NOT-FOUND        (err u101))
(define-constant ERR-ITEM-ALREADY-EXISTS   (err u102))
(define-constant ERR-NOT-ITEM-OWNER        (err u103))
(define-constant ERR-ITEM-LOCKED           (err u104))
(define-constant ERR-ITEM-NOT-LOCKED       (err u105))
(define-constant ERR-TRADE-NOT-FOUND       (err u106))
(define-constant ERR-TRADE-ALREADY-EXISTS  (err u107))
(define-constant ERR-TRADE-EXPIRED         (err u108))
(define-constant ERR-TRADE-NOT-PENDING     (err u109))
(define-constant ERR-INVALID-RARITY        (err u110))
(define-constant ERR-PLATFORM-NOT-FOUND    (err u111))
(define-constant ERR-PLATFORM-EXISTS       (err u112))
(define-constant ERR-INSUFFICIENT-FUNDS    (err u113))
(define-constant ERR-INVALID-PRICE         (err u114))
(define-constant ERR-SELF-TRADE            (err u115))
(define-constant ERR-ITEM-NOT-TRADEABLE    (err u116))
(define-constant ERR-MAX-ITEMS-REACHED     (err u117))
(define-constant ERR-INVALID-NAME          (err u118))
(define-constant ERR-PLATFORM-INACTIVE     (err u119))
(define-constant ERR-WRONG-RECIPIENT       (err u120))

;; Rarity tiers (u1 = Common, u2 = Uncommon, u3 = Rare, u4 = Epic, u5 = Legendary)
(define-constant RARITY-COMMON    u1)
(define-constant RARITY-UNCOMMON  u2)
(define-constant RARITY-RARE      u3)
(define-constant RARITY-EPIC      u4)
(define-constant RARITY-LEGENDARY u5)

;; Trade states
(define-constant TRADE-PENDING   u1)
(define-constant TRADE-ACCEPTED  u2)
(define-constant TRADE-CANCELLED u3)
(define-constant TRADE-EXPIRED   u4)

;; Protocol fee in basis points (250 = 2.5%)
(define-constant PROTOCOL-FEE-BPS u250)

;; Trade expiry window in blocks (~7 days at ~10 min/block)
(define-constant TRADE-EXPIRY-BLOCKS u1008)

;; Maximum items per player
(define-constant MAX-ITEMS-PER-PLAYER u500)

;; ============================================================
;; DATA MAPS AND VARS
;; ============================================================

;; Global counters
(define-data-var next-item-id     uint u1)
(define-data-var next-trade-id    uint u1)
(define-data-var next-platform-id uint u1)
(define-data-var total-items      uint u0)
(define-data-var total-trades     uint u0)
(define-data-var treasury-balance uint u0)

;; Platforms registry
(define-map platforms
  { platform-id: uint }
  {
    name:       (string-ascii 64),
    operator:   principal,
    active:     bool,
    item-count: uint,
    created-at: uint
  }
)

;; Platform operator lookup
(define-map platform-by-operator
  { operator: principal }
  { platform-id: uint }
)

;; Item registry - core metadata
(define-map items
  { item-id: uint }
  {
    name:           (string-ascii 64),
    description:    (string-ascii 256),
    owner:          principal,
    platform-id:    uint,
    rarity:         uint,
    tradeable:      bool,
    locked:         bool,
    price:          uint,
    minted-at:      uint,
    transferred-at: uint,
    transfer-count: uint
  }
)

;; Item hash for authenticity verification (platform-provided fingerprint)
(define-map item-hashes
  { item-id: uint }
  { hash: (buff 32) }
)

;; Track item count per player
(define-map player-item-count
  { player: principal }
  { count: uint }
)

;; Player item index for enumeration
(define-map player-items
  { player: principal, index: uint }
  { item-id: uint }
)

;; Reverse lookup: item-id -> player index slot
(define-map item-player-index
  { item-id: uint }
  { index: uint }
)

;; Trade offers
(define-map trades
  { trade-id: uint }
  {
    initiator:       principal,
    counterparty:    principal,
    offered-item-id: uint,
    wanted-item-id:  uint,
    stx-top-up:      uint,
    stx-ask:         uint,
    status:          uint,
    created-at:      uint,
    expires-at:      uint,
    settled-at:      uint
  }
)

;; Direct STX sale listings
(define-map listings
  { item-id: uint }
  {
    seller:    principal,
    price:     uint,
    listed-at: uint
  }
)

;; Authorized minters per platform
(define-map platform-minters
  { platform-id: uint, minter: principal }
  { authorized: bool }
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

(define-read-only (get-item (item-id uint))
  (map-get? items { item-id: item-id })
)

(define-read-only (get-item-hash (item-id uint))
  (map-get? item-hashes { item-id: item-id })
)

(define-read-only (get-trade (trade-id uint))
  (map-get? trades { trade-id: trade-id })
)

(define-read-only (get-platform (platform-id uint))
  (map-get? platforms { platform-id: platform-id })
)

(define-read-only (get-listing (item-id uint))
  (map-get? listings { item-id: item-id })
)

(define-read-only (get-player-item-count (player principal))
  (default-to u0 (get count (map-get? player-item-count { player: player })))
)

(define-read-only (get-player-item-at (player principal) (index uint))
  (map-get? player-items { player: player, index: index })
)

(define-read-only (get-next-item-id)
  (var-get next-item-id)
)

(define-read-only (get-next-trade-id)
  (var-get next-trade-id)
)

(define-read-only (get-total-items)
  (var-get total-items)
)

(define-read-only (get-total-trades)
  (var-get total-trades)
)

(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

(define-read-only (is-platform-minter (platform-id uint) (minter principal))
  (default-to false
    (get authorized
      (map-get? platform-minters { platform-id: platform-id, minter: minter })
    )
  )
)

(define-read-only (get-rarity-name (rarity uint))
  (if (is-eq rarity RARITY-COMMON)    "Common"
  (if (is-eq rarity RARITY-UNCOMMON)  "Uncommon"
  (if (is-eq rarity RARITY-RARE)      "Rare"
  (if (is-eq rarity RARITY-EPIC)      "Epic"
  (if (is-eq rarity RARITY-LEGENDARY) "Legendary"
  "Unknown")))))
)

(define-read-only (verify-item-authenticity (item-id uint) (expected-hash (buff 32)))
  (match (map-get? item-hashes { item-id: item-id })
    hash-entry (ok (is-eq (get hash hash-entry) expected-hash))
    (err ERR-ITEM-NOT-FOUND)
  )
)

(define-read-only (is-trade-active (trade-id uint))
  (match (map-get? trades { trade-id: trade-id })
    trade (and
             (is-eq (get status trade) TRADE-PENDING)
             (< stacks-block-height (get expires-at trade))
           )
    false
  )
)

(define-read-only (get-protocol-fee (amount uint))
  (/ (* amount PROTOCOL-FEE-BPS) u10000)
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-valid-rarity (rarity uint))
  (and (>= rarity RARITY-COMMON) (<= rarity RARITY-LEGENDARY))
)

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-platform-operator (platform-id uint))
  (match (map-get? platforms { platform-id: platform-id })
    platform (is-eq tx-sender (get operator platform))
    false
  )
)

(define-private (is-authorized-for-platform (platform-id uint))
  (or
    (is-platform-operator platform-id)
    (is-platform-minter platform-id tx-sender)
  )
)

(define-private (add-item-to-player (player principal) (item-id uint))
  (let (
    (current-count (get-player-item-count player))
    (new-index     current-count)
  )
    (map-set player-items
      { player: player, index: new-index }
      { item-id: item-id }
    )
    (map-set item-player-index
      { item-id: item-id }
      { index: new-index }
    )
    (map-set player-item-count
      { player: player }
      { count: (+ current-count u1) }
    )
  )
)

(define-private (remove-item-from-player (player principal) (item-id uint))
  (let (
    (current-count (get-player-item-count player))
    (last-index    (- current-count u1))
  )
    (match (map-get? item-player-index { item-id: item-id })
      item-index-entry
        (let ((item-index (get index item-index-entry)))
          ;; If the removed item is not the last slot, swap last item into its slot
          (if (< item-index last-index)
            (match (map-get? player-items { player: player, index: last-index })
              last-entry
                (let ((last-item-id (get item-id last-entry)))
                  (map-set player-items
                    { player: player, index: item-index }
                    { item-id: last-item-id }
                  )
                  (map-set item-player-index
                    { item-id: last-item-id }
                    { index: item-index }
                  )
                  true
                )
              false
            )
            true
          )
          ;; Clear last slot and remove index entry
          (map-delete player-items      { player: player, index: last-index })
          (map-delete item-player-index { item-id: item-id })
          (map-set player-item-count
            { player: player }
            { count: last-index }
          )
        )
      false
    )
  )
)

(define-private (transfer-item-ownership (item-id uint) (from principal) (to principal))
  (match (map-get? items { item-id: item-id })
    item
      (begin
        (remove-item-from-player from item-id)
        (add-item-to-player to item-id)
        (map-set items { item-id: item-id }
          (merge item {
            owner:          to,
            transferred-at: stacks-block-height,
            transfer-count: (+ (get transfer-count item) u1)
          })
        )
        true
      )
    false
  )
)

;; ============================================================
;; PLATFORM MANAGEMENT
;; ============================================================

;; Register a new gaming platform
(define-public (register-platform (name (string-ascii 64)))
  (let ((platform-id (var-get next-platform-id)))
    (asserts! (> (len name) u0) ERR-INVALID-NAME)
    (asserts!
      (is-none (map-get? platform-by-operator { operator: tx-sender }))
      ERR-PLATFORM-EXISTS
    )
    (map-set platforms
      { platform-id: platform-id }
      {
        name:       name,
        operator:   tx-sender,
        active:     true,
        item-count: u0,
        created-at: stacks-block-height
      }
    )
    (map-set platform-by-operator
      { operator: tx-sender }
      { platform-id: platform-id }
    )
    (var-set next-platform-id (+ platform-id u1))
    (ok platform-id)
  )
)

;; Toggle platform active status (contract owner only)
(define-public (set-platform-active (platform-id uint) (active bool))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? platforms { platform-id: platform-id })
      platform
        (begin
          (map-set platforms { platform-id: platform-id }
            (merge platform { active: active })
          )
          (ok true)
        )
      ERR-PLATFORM-NOT-FOUND
    )
  )
)

;; Authorize or revoke a minter for a platform
(define-public (set-platform-minter (platform-id uint) (minter principal) (authorized bool))
  (begin
    (asserts! (is-platform-operator platform-id) ERR-NOT-AUTHORIZED)
    (map-set platform-minters
      { platform-id: platform-id, minter: minter }
      { authorized: authorized }
    )
    (ok true)
  )
)

;; ============================================================
;; ITEM MINTING
;; ============================================================

;; Mint a single new in-game item
(define-public (mint-item
  (name        (string-ascii 64))
  (description (string-ascii 256))
  (recipient   principal)
  (platform-id uint)
  (rarity      uint)
  (tradeable   bool)
  (item-hash   (buff 32))
)
  (let (
    (item-id      (var-get next-item-id))
    (player-count (get-player-item-count recipient))
  )
    (asserts! (> (len name) u0)                     ERR-INVALID-NAME)
    (asserts! (is-valid-rarity rarity)              ERR-INVALID-RARITY)
    (asserts! (is-authorized-for-platform platform-id) ERR-NOT-AUTHORIZED)
    (asserts! (< player-count MAX-ITEMS-PER-PLAYER)  ERR-MAX-ITEMS-REACHED)
    (match (map-get? platforms { platform-id: platform-id })
      platform
        (begin
          (asserts! (get active platform) ERR-PLATFORM-INACTIVE)
          (map-set items { item-id: item-id }
            {
              name:           name,
              description:    description,
              owner:          recipient,
              platform-id:    platform-id,
              rarity:         rarity,
              tradeable:      tradeable,
              locked:         false,
              price:          u0,
              minted-at:      stacks-block-height,
              transferred-at: stacks-block-height,
              transfer-count: u0
            }
          )
          (map-set item-hashes { item-id: item-id } { hash: item-hash })
          (add-item-to-player recipient item-id)
          (map-set platforms { platform-id: platform-id }
            (merge platform { item-count: (+ (get item-count platform) u1) })
          )
          (var-set next-item-id (+ item-id u1))
          (var-set total-items  (+ (var-get total-items) u1))
          (ok item-id)
        )
      ERR-PLATFORM-NOT-FOUND
    )
  )
)

;; ============================================================
;; ITEM MANAGEMENT
;; ============================================================

;; Lock an item (owner-initiated, prevents trading/transfer)
(define-public (lock-item (item-id uint))
  (match (map-get? items { item-id: item-id })
    item
      (begin
        (asserts! (is-eq tx-sender (get owner item)) ERR-NOT-ITEM-OWNER)
        (asserts! (not (get locked item))             ERR-ITEM-LOCKED)
        (map-set items { item-id: item-id }
          (merge item { locked: true })
        )
        (ok true)
      )
    ERR-ITEM-NOT-FOUND
  )
)

;; Unlock an item (owner-initiated)
(define-public (unlock-item (item-id uint))
  (match (map-get? items { item-id: item-id })
    item
      (begin
        (asserts! (is-eq tx-sender (get owner item)) ERR-NOT-ITEM-OWNER)
        (asserts! (get locked item)                   ERR-ITEM-NOT-LOCKED)
        (map-set items { item-id: item-id }
          (merge item { locked: false })
        )
        (ok true)
      )
    ERR-ITEM-NOT-FOUND
  )
)

;; Platform operator can lock/unlock items (e.g., dispute resolution)
(define-public (platform-lock-item (item-id uint) (locked bool))
  (match (map-get? items { item-id: item-id })
    item
      (begin
        (asserts! (is-platform-operator (get platform-id item)) ERR-NOT-AUTHORIZED)
        (map-set items { item-id: item-id }
          (merge item { locked: locked })
        )
        (ok true)
      )
    ERR-ITEM-NOT-FOUND
  )
)

;; Update item tradeability flag
(define-public (set-item-tradeable (item-id uint) (tradeable bool))
  (match (map-get? items { item-id: item-id })
    item
      (begin
        (asserts!
          (or
            (is-eq tx-sender (get owner item))
            (is-platform-operator (get platform-id item))
          )
          ERR-NOT-AUTHORIZED
        )
        (map-set items { item-id: item-id }
          (merge item { tradeable: tradeable })
        )
        (ok true)
      )
    ERR-ITEM-NOT-FOUND
  )
)

;; Gift/transfer item directly with no payment
(define-public (transfer-item (item-id uint) (recipient principal))
  (match (map-get? items { item-id: item-id })
    item
      (begin
        (asserts! (is-eq tx-sender (get owner item)) ERR-NOT-ITEM-OWNER)
        (asserts! (not (get locked item))             ERR-ITEM-LOCKED)
        (asserts! (get tradeable item)                ERR-ITEM-NOT-TRADEABLE)
        (asserts! (not (is-eq tx-sender recipient))   ERR-SELF-TRADE)
        (asserts!
          (< (get-player-item-count recipient) MAX-ITEMS-PER-PLAYER)
          ERR-MAX-ITEMS-REACHED
        )
        ;; Cancel any active listing
        (map-delete listings { item-id: item-id })
        (map-set items { item-id: item-id }
          (merge item { price: u0 })
        )
        (transfer-item-ownership item-id tx-sender recipient)
        (ok true)
      )
    ERR-ITEM-NOT-FOUND
  )
)

;; Cross-platform transfer initiated by the source platform operator
(define-public (cross-platform-transfer
  (item-id         uint)
  (from            principal)
  (to              principal)
  (new-platform-id uint)
  (new-hash        (buff 32))
)
  (match (map-get? items { item-id: item-id })
    item
      (begin
        (asserts! (is-platform-operator (get platform-id item)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq from (get owner item))                  ERR-NOT-ITEM-OWNER)
        (asserts! (not (get locked item))                        ERR-ITEM-LOCKED)
        (asserts! (get tradeable item)                           ERR-ITEM-NOT-TRADEABLE)
        (asserts! (not (is-eq from to))                          ERR-SELF-TRADE)
        (asserts!
          (< (get-player-item-count to) MAX-ITEMS-PER-PLAYER)
          ERR-MAX-ITEMS-REACHED
        )
        (match (map-get? platforms { platform-id: new-platform-id })
          dest-platform
            (begin
              (asserts! (get active dest-platform) ERR-PLATFORM-INACTIVE)
              ;; Re-hash item for destination platform context
              (map-set item-hashes { item-id: item-id } { hash: new-hash })
              ;; Re-associate item with new platform
              (map-set items { item-id: item-id }
                (merge item { platform-id: new-platform-id })
              )
              (map-delete listings { item-id: item-id })
              (transfer-item-ownership item-id from to)
              (ok true)
            )
          ERR-PLATFORM-NOT-FOUND
        )
      )
    ERR-ITEM-NOT-FOUND
  )
)

;; ============================================================
;; STX MARKETPLACE - DIRECT LISTINGS
;; ============================================================

;; List an item for direct STX sale
(define-public (list-item-for-sale (item-id uint) (price uint))
  (match (map-get? items { item-id: item-id })
    item
      (begin
        (asserts! (is-eq tx-sender (get owner item)) ERR-NOT-ITEM-OWNER)
        (asserts! (not (get locked item))             ERR-ITEM-LOCKED)
        (asserts! (get tradeable item)                ERR-ITEM-NOT-TRADEABLE)
        (asserts! (> price u0)                        ERR-INVALID-PRICE)
        (map-set listings { item-id: item-id }
          {
            seller:    tx-sender,
            price:     price,
            listed-at: stacks-block-height
          }
        )
        (map-set items { item-id: item-id }
          (merge item { price: price })
        )
        (ok true)
      )
    ERR-ITEM-NOT-FOUND
  )
)

;; Remove an item from sale
(define-public (delist-item (item-id uint))
  (match (map-get? items { item-id: item-id })
    item
      (begin
        (asserts! (is-eq tx-sender (get owner item)) ERR-NOT-ITEM-OWNER)
        (map-delete listings { item-id: item-id })
        (map-set items { item-id: item-id }
          (merge item { price: u0 })
        )
        (ok true)
      )
    ERR-ITEM-NOT-FOUND
  )
)

;; Buy a listed item with STX - protocol fee deducted automatically
(define-public (buy-item (item-id uint))
  (match (map-get? listings { item-id: item-id })
    listing
      (let (
        (seller        (get seller listing))
        (price         (get price listing))
        (protocol-fee  (get-protocol-fee price))
        (seller-payout (- price protocol-fee))
      )
        (asserts! (not (is-eq tx-sender seller)) ERR-SELF-TRADE)
        (asserts!
          (< (get-player-item-count tx-sender) MAX-ITEMS-PER-PLAYER)
          ERR-MAX-ITEMS-REACHED
        )
        ;; Collect protocol fee into contract treasury
        (try! (stx-transfer? protocol-fee tx-sender (as-contract tx-sender)))
        (var-set treasury-balance (+ (var-get treasury-balance) protocol-fee))
        ;; Pay seller remainder
        (try! (stx-transfer? seller-payout tx-sender seller))
        ;; Transfer item ownership
        (map-delete listings { item-id: item-id })
        (match (map-get? items { item-id: item-id })
          item
            (begin
              (map-set items { item-id: item-id }
                (merge item { price: u0 })
              )
              (transfer-item-ownership item-id seller tx-sender)
              (ok true)
            )
          ERR-ITEM-NOT-FOUND
        )
      )
    ERR-ITEM-NOT-FOUND
  )
)

;; ============================================================
;; PLAYER-TO-PLAYER TRADE SETTLEMENT
;; ============================================================

;; Initiate a trade offer (item-for-item with optional STX sweetener on either side)
(define-public (initiate-trade
  (offered-item-id uint)
  (wanted-item-id  uint)
  (counterparty    principal)
  (stx-top-up      uint)
  (stx-ask         uint)
)
  (let ((trade-id (var-get next-trade-id)))
    (asserts! (not (is-eq tx-sender counterparty)) ERR-SELF-TRADE)
    (match (map-get? items { item-id: offered-item-id })
      offered-item
        (begin
          (asserts! (is-eq tx-sender (get owner offered-item)) ERR-NOT-ITEM-OWNER)
          (asserts! (not (get locked offered-item))             ERR-ITEM-LOCKED)
          (asserts! (get tradeable offered-item)                ERR-ITEM-NOT-TRADEABLE)
          (match (map-get? items { item-id: wanted-item-id })
            wanted-item
              (begin
                (asserts! (is-eq counterparty (get owner wanted-item)) ERR-WRONG-RECIPIENT)
                (asserts! (not (get locked wanted-item))                ERR-ITEM-LOCKED)
                (asserts! (get tradeable wanted-item)                   ERR-ITEM-NOT-TRADEABLE)
                ;; Hold any STX top-up from initiator in escrow
                (if (> stx-top-up u0)
                  (try! (stx-transfer? stx-top-up tx-sender (as-contract tx-sender)))
                  true
                )
                ;; Lock both items for the duration of the trade
                (map-set items { item-id: offered-item-id }
                  (merge offered-item { locked: true })
                )
                (map-set items { item-id: wanted-item-id }
                  (merge wanted-item { locked: true })
                )
                (map-set trades { trade-id: trade-id }
                  {
                    initiator:       tx-sender,
                    counterparty:    counterparty,
                    offered-item-id: offered-item-id,
                    wanted-item-id:  wanted-item-id,
                    stx-top-up:      stx-top-up,
                    stx-ask:         stx-ask,
                    status:          TRADE-PENDING,
                    created-at:      stacks-block-height,
                    expires-at:      (+ stacks-block-height TRADE-EXPIRY-BLOCKS),
                    settled-at:      u0
                  }
                )
                (var-set next-trade-id (+ trade-id u1))
                (var-set total-trades  (+ (var-get total-trades) u1))
                (ok trade-id)
              )
            ERR-ITEM-NOT-FOUND
          )
        )
      ERR-ITEM-NOT-FOUND
    )
  )
)

;; Accept a pending trade offer - atomically swaps items and settles STX
(define-public (accept-trade (trade-id uint))
  (match (map-get? trades { trade-id: trade-id })
    trade
      (begin
        (asserts! (is-eq tx-sender (get counterparty trade))     ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status trade) TRADE-PENDING)        ERR-TRADE-NOT-PENDING)
        (asserts! (< stacks-block-height (get expires-at trade))  ERR-TRADE-EXPIRED)
        (let (
          (initiator       (get initiator trade))
          (offered-item-id (get offered-item-id trade))
          (wanted-item-id  (get wanted-item-id trade))
          (stx-top-up      (get stx-top-up trade))
          (stx-ask         (get stx-ask trade))
        )
          ;; Collect STX ask from counterparty if required
          (if (> stx-ask u0)
            (try! (stx-transfer? stx-ask tx-sender (as-contract tx-sender)))
            true
          )
          ;; Unlock items prior to ownership swap
          (match (map-get? items { item-id: offered-item-id })
            oi (map-set items { item-id: offered-item-id } (merge oi { locked: false }))
            false
          )
          (match (map-get? items { item-id: wanted-item-id })
            wi (map-set items { item-id: wanted-item-id } (merge wi { locked: false }))
            false
          )
          ;; Atomic item swap
          (transfer-item-ownership offered-item-id initiator tx-sender)
          (transfer-item-ownership wanted-item-id  tx-sender initiator)
          ;; Release escrowed STX: top-up to counterparty, ask to initiator
          (if (> stx-top-up u0)
            (try!
              (as-contract
                (stx-transfer? stx-top-up tx-sender (get counterparty trade))
              )
            )
            true
          )
          (if (> stx-ask u0)
            (try!
              (as-contract
                (stx-transfer? stx-ask tx-sender (get initiator trade))
              )
            )
            true
          )
          (map-set trades { trade-id: trade-id }
            (merge trade {
              status:     TRADE-ACCEPTED,
              settled-at: stacks-block-height
            })
          )
          (ok true)
        )
      )
    ERR-TRADE-NOT-FOUND
  )
)

;; Cancel a pending trade (initiator or counterparty)
(define-public (cancel-trade (trade-id uint))
  (match (map-get? trades { trade-id: trade-id })
    trade
      (begin
        (asserts! (is-eq (get status trade) TRADE-PENDING) ERR-TRADE-NOT-PENDING)
        (asserts!
          (or
            (is-eq tx-sender (get initiator trade))
            (is-eq tx-sender (get counterparty trade))
          )
          ERR-NOT-AUTHORIZED
        )
        (let (
          (offered-item-id (get offered-item-id trade))
          (wanted-item-id  (get wanted-item-id trade))
          (stx-top-up      (get stx-top-up trade))
          (initiator        (get initiator trade))
        )
          ;; Unlock items
          (match (map-get? items { item-id: offered-item-id })
            oi (map-set items { item-id: offered-item-id } (merge oi { locked: false }))
            false
          )
          (match (map-get? items { item-id: wanted-item-id })
            wi (map-set items { item-id: wanted-item-id } (merge wi { locked: false }))
            false
          )
          ;; Refund escrowed STX top-up to initiator
          (if (> stx-top-up u0)
            (try! (as-contract (stx-transfer? stx-top-up tx-sender initiator)))
            true
          )
          (map-set trades { trade-id: trade-id }
            (merge trade { status: TRADE-CANCELLED })
          )
          (ok true)
        )
      )
    ERR-TRADE-NOT-FOUND
  )
)

;; Expire a trade after its deadline has passed (callable by anyone)
(define-public (expire-trade (trade-id uint))
  (match (map-get? trades { trade-id: trade-id })
    trade
      (begin
        (asserts! (is-eq (get status trade) TRADE-PENDING)          ERR-TRADE-NOT-PENDING)
        (asserts! (>= stacks-block-height (get expires-at trade))    ERR-TRADE-NOT-PENDING)
        (let (
          (offered-item-id (get offered-item-id trade))
          (wanted-item-id  (get wanted-item-id trade))
          (stx-top-up      (get stx-top-up trade))
          (initiator        (get initiator trade))
        )
          (match (map-get? items { item-id: offered-item-id })
            oi (map-set items { item-id: offered-item-id } (merge oi { locked: false }))
            false
          )
          (match (map-get? items { item-id: wanted-item-id })
            wi (map-set items { item-id: wanted-item-id } (merge wi { locked: false }))
            false
          )
          ;; Refund escrowed STX to initiator
          (if (> stx-top-up u0)
            (try! (as-contract (stx-transfer? stx-top-up tx-sender initiator)))
            true
          )
          (map-set trades { trade-id: trade-id }
            (merge trade { status: TRADE-EXPIRED })
          )
          (ok true)
        )
      )
    ERR-TRADE-NOT-FOUND
  )
)

;; ============================================================
;; RARITY VERIFICATION AND UPGRADES
;; ============================================================

;; Platform-attested rarity upgrade with updated authenticity hash
(define-public (attest-rarity-upgrade
  (item-id    uint)
  (new-rarity uint)
  (new-hash   (buff 32))
)
  (match (map-get? items { item-id: item-id })
    item
      (begin
        (asserts! (is-platform-operator (get platform-id item)) ERR-NOT-AUTHORIZED)
        (asserts! (is-valid-rarity new-rarity)                   ERR-INVALID-RARITY)
        ;; Rarity can only increase
        (asserts! (> new-rarity (get rarity item))               ERR-INVALID-RARITY)
        (map-set items { item-id: item-id }
          (merge item { rarity: new-rarity })
        )
        ;; New hash reflects upgraded item state
        (map-set item-hashes { item-id: item-id } { hash: new-hash })
        (ok true)
      )
    ERR-ITEM-NOT-FOUND
  )
)

;; ============================================================
;; ADMIN AND TREASURY
;; ============================================================

;; Withdraw accumulated protocol fees (contract owner only)
(define-public (withdraw-treasury (amount uint) (recipient principal))
  (begin
    (asserts! (is-contract-owner)                            ERR-NOT-AUTHORIZED)
    (asserts! (<= amount (var-get treasury-balance))         ERR-INSUFFICIENT-FUNDS)
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    (ok true)
  )
)

;; Emergency burn/destroy an item (platform operator only - e.g., duplication exploits)
(define-public (burn-item (item-id uint))
  (match (map-get? items { item-id: item-id })
    item
      (begin
        (asserts! (is-platform-operator (get platform-id item)) ERR-NOT-AUTHORIZED)
        (let ((owner (get owner item)))
          (remove-item-from-player owner item-id)
          (map-delete items       { item-id: item-id })
          (map-delete item-hashes { item-id: item-id })
          (map-delete listings    { item-id: item-id })
          (var-set total-items (- (var-get total-items) u1))
          (ok true)
        )
      )
    ERR-ITEM-NOT-FOUND
  )
)
