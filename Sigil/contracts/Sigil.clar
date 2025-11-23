;; Sigil - Peer-to-Peer Mutual Insurance Protocol
;; A decentralized insurance pool with community-driven claims assessment
;; Version: 1.0.1

;; ============================================================================
;; CONSTANTS & ERROR CODES
;; ============================================================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-POOL-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-MEMBER (err u102))
(define-constant ERR-NOT-MEMBER (err u103))
(define-constant ERR-INSUFFICIENT-STAKE (err u104))
(define-constant ERR-POOL-INACTIVE (err u105))
(define-constant ERR-CLAIM-NOT-FOUND (err u106))
(define-constant ERR-CLAIM-EXPIRED (err u107))
(define-constant ERR-ALREADY-VOTED (err u108))
(define-constant ERR-INVALID-VOTE (err u109))
(define-constant ERR-CLAIM-NOT-PENDING (err u110))
(define-constant ERR-INSUFFICIENT-POOL-BALANCE (err u111))
(define-constant ERR-INVALID-AMOUNT (err u112))
(define-constant ERR-COOLDOWN-ACTIVE (err u113))
(define-constant ERR-MAX-COVERAGE-EXCEEDED (err u114))
(define-constant ERR-INVALID-PARAMETERS (err u115))
(define-constant ERR-POOL-EXISTS (err u116))

;; Contract parameters
(define-constant CONTRACT-OWNER tx-sender)
(define-constant CLAIM-VOTING-PERIOD u144) ;; ~1 day in blocks
(define-constant CLAIM-COOLDOWN-PERIOD u4320) ;; ~30 days
(define-constant MIN-STAKE-AMOUNT u1000000) ;; 1 STX minimum
(define-constant VOTING-QUORUM-PERCENT u51) ;; 51% quorum
(define-constant PROTOCOL-FEE-PERCENT u2) ;; 2% protocol fee
(define-constant MAX-COVERAGE-MULTIPLIER u5) ;; Max 5x stake as coverage

;; Claim status enum
(define-constant CLAIM-STATUS-PENDING u0)
(define-constant CLAIM-STATUS-APPROVED u1)
(define-constant CLAIM-STATUS-REJECTED u2)
(define-constant CLAIM-STATUS-PAID u3)

;; ============================================================================
;; DATA MAPS & VARIABLES
;; ============================================================================

;; Insurance pools
(define-map pools
  { pool-id: uint }
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    creator: principal,
    min-stake: uint,
    max-coverage: uint,
    total-staked: uint,
    member-count: uint,
    total-claims-paid: uint,
    active: bool,
    created-at: uint
  }
)

;; Pool members
(define-map pool-members
  { pool-id: uint, member: principal }
  {
    stake-amount: uint,
    coverage-amount: uint,
    joined-at: uint,
    last-claim-at: uint,
    total-claims: uint,
    active: bool
  }
)

;; Claims
(define-map claims
  { claim-id: uint }
  {
    pool-id: uint,
    claimant: principal,
    amount: uint,
    evidence-uri: (string-ascii 256),
    description: (string-ascii 500),
    status: uint,
    votes-for: uint,
    votes-against: uint,
    created-at: uint,
    resolved-at: (optional uint)
  }
)

;; Claim votes
(define-map claim-votes
  { claim-id: uint, voter: principal }
  { 
    vote: bool,
    voting-power: uint,
    voted-at: uint
  }
)

;; Protocol state
(define-data-var pool-nonce uint u0)
(define-data-var claim-nonce uint u0)
(define-data-var protocol-fees-collected uint u0)
(define-data-var paused bool false)

;; ============================================================================
;; PRIVATE FUNCTIONS
;; ============================================================================

;; Get minimum of two uints
(define-private (min-uint (a uint) (b uint))
  (if (<= a b) a b)
)

;; Calculate protocol fee
(define-private (calculate-protocol-fee (amount uint))
  (/ (* amount PROTOCOL-FEE-PERCENT) u100)
)

;; Calculate net amount after protocol fee
(define-private (calculate-net-amount (amount uint))
  (- amount (calculate-protocol-fee amount))
)

;; Check if claim voting period has ended
(define-private (is-voting-period-ended (claim-created-at uint))
  (>= stacks-block-height (+ claim-created-at CLAIM-VOTING-PERIOD))
)

;; Check if member is in cooldown period
(define-private (is-in-cooldown (last-claim-at uint))
  (< stacks-block-height (+ last-claim-at CLAIM-COOLDOWN-PERIOD))
)

;; Calculate voting power based on stake
(define-private (get-voting-power (pool-id uint) (voter principal))
  (match (map-get? pool-members { pool-id: pool-id, member: voter })
    member-data (get stake-amount member-data)
    u0
  )
)

;; Check if quorum is reached
(define-private (is-quorum-reached (pool-id uint) (votes-for uint) (votes-against uint))
  (match (map-get? pools { pool-id: pool-id })
    pool-data 
    (let
      (
        (total-votes (+ votes-for votes-against))
        (total-staked (get total-staked pool-data))
        (required-votes (/ (* total-staked VOTING-QUORUM-PERCENT) u100))
      )
      (>= total-votes required-votes)
    )
    false
  )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - POOL MANAGEMENT
;; ============================================================================

;; Create a new insurance pool
(define-public (create-pool 
  (name (string-ascii 50))
  (description (string-ascii 200))
  (min-stake uint)
  (max-coverage uint))
  (let
    (
      (pool-id (var-get pool-nonce))
    )
    ;; Validate parameters
    (asserts! (>= min-stake MIN-STAKE-AMOUNT) ERR-INVALID-PARAMETERS)
    (asserts! (> max-coverage u0) ERR-INVALID-PARAMETERS)
    (asserts! (is-none (map-get? pools { pool-id: pool-id })) ERR-POOL-EXISTS)
    
    ;; Create pool
    (map-set pools
      { pool-id: pool-id }
      {
        name: name,
        description: description,
        creator: tx-sender,
        min-stake: min-stake,
        max-coverage: max-coverage,
        total-staked: u0,
        member-count: u0,
        total-claims-paid: u0,
        active: true,
        created-at: stacks-block-height
      }
    )
    
    ;; Increment pool nonce
    (var-set pool-nonce (+ pool-id u1))
    
    (ok pool-id)
  )
)

;; Join an insurance pool by staking STX
(define-public (join-pool (pool-id uint) (stake-amount uint))
  (let
    (
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-POOL-NOT-FOUND))
      (existing-member (map-get? pool-members { pool-id: pool-id, member: tx-sender }))
      (net-stake (calculate-net-amount stake-amount))
      (protocol-fee (calculate-protocol-fee stake-amount))
      (coverage-amount (min-uint (* stake-amount MAX-COVERAGE-MULTIPLIER) (get max-coverage pool)))
    )
    ;; Validations
    (asserts! (not (var-get paused)) ERR-NOT-AUTHORIZED)
    (asserts! (get active pool) ERR-POOL-INACTIVE)
    (asserts! (is-none existing-member) ERR-ALREADY-MEMBER)
    (asserts! (>= stake-amount (get min-stake pool)) ERR-INSUFFICIENT-STAKE)
    (asserts! (> stake-amount u0) ERR-INVALID-AMOUNT)
    
    ;; Transfer stake to contract
    (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))
    
    ;; Add member to pool
    (map-set pool-members
      { pool-id: pool-id, member: tx-sender }
      {
        stake-amount: net-stake,
        coverage-amount: coverage-amount,
        joined-at: stacks-block-height,
        last-claim-at: u0,
        total-claims: u0,
        active: true
      }
    )
    
    ;; Update pool totals
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        total-staked: (+ (get total-staked pool) net-stake),
        member-count: (+ (get member-count pool) u1)
      })
    )
    
    ;; Collect protocol fee
    (var-set protocol-fees-collected 
      (+ (var-get protocol-fees-collected) protocol-fee))
    
    (ok true)
  )
)

;; Add more stake to existing membership
(define-public (increase-stake (pool-id uint) (additional-stake uint))
  (let
    (
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-POOL-NOT-FOUND))
      (member-data (unwrap! (map-get? pool-members { pool-id: pool-id, member: tx-sender }) ERR-NOT-MEMBER))
      (net-stake (calculate-net-amount additional-stake))
      (protocol-fee (calculate-protocol-fee additional-stake))
      (new-total-stake (+ (get stake-amount member-data) net-stake))
      (new-coverage (min-uint (* new-total-stake MAX-COVERAGE-MULTIPLIER) (get max-coverage pool)))
    )
    ;; Validations
    (asserts! (not (var-get paused)) ERR-NOT-AUTHORIZED)
    (asserts! (get active pool) ERR-POOL-INACTIVE)
    (asserts! (get active member-data) ERR-NOT-MEMBER)
    (asserts! (> additional-stake u0) ERR-INVALID-AMOUNT)
    
    ;; Transfer additional stake
    (try! (stx-transfer? additional-stake tx-sender (as-contract tx-sender)))
    
    ;; Update member stake
    (map-set pool-members
      { pool-id: pool-id, member: tx-sender }
      (merge member-data {
        stake-amount: new-total-stake,
        coverage-amount: new-coverage
      })
    )
    
    ;; Update pool total
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        total-staked: (+ (get total-staked pool) net-stake)
      })
    )
    
    ;; Collect protocol fee
    (var-set protocol-fees-collected 
      (+ (var-get protocol-fees-collected) protocol-fee))
    
    (ok new-total-stake)
  )
)

;; Leave pool and withdraw stake (if no pending claims)
(define-public (leave-pool (pool-id uint))
  (let
    (
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-POOL-NOT-FOUND))
      (member-data (unwrap! (map-get? pool-members { pool-id: pool-id, member: tx-sender }) ERR-NOT-MEMBER))
      (stake-to-return (get stake-amount member-data))
    )
    ;; Validations
    (asserts! (get active member-data) ERR-NOT-MEMBER)
    
    ;; Return stake to member
    (try! (as-contract (stx-transfer? stake-to-return tx-sender tx-sender)))
    
    ;; Mark member as inactive
    (map-set pool-members
      { pool-id: pool-id, member: tx-sender }
      (merge member-data { active: false })
    )
    
    ;; Update pool totals
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        total-staked: (- (get total-staked pool) stake-to-return),
        member-count: (- (get member-count pool) u1)
      })
    )
    
    (ok stake-to-return)
  )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - CLAIMS MANAGEMENT
;; ============================================================================

;; Submit a new claim
(define-public (submit-claim 
  (pool-id uint)
  (amount uint)
  (evidence-uri (string-ascii 256))
  (description (string-ascii 500)))
  (let
    (
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-POOL-NOT-FOUND))
      (member-data (unwrap! (map-get? pool-members { pool-id: pool-id, member: tx-sender }) ERR-NOT-MEMBER))
      (claim-id (var-get claim-nonce))
    )
    ;; Validations
    (asserts! (not (var-get paused)) ERR-NOT-AUTHORIZED)
    (asserts! (get active pool) ERR-POOL-INACTIVE)
    (asserts! (get active member-data) ERR-NOT-MEMBER)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= amount (get coverage-amount member-data)) ERR-MAX-COVERAGE-EXCEEDED)
    (asserts! (<= amount (get total-staked pool)) ERR-INSUFFICIENT-POOL-BALANCE)
    
    ;; Check cooldown period
    (asserts! (or 
      (is-eq (get last-claim-at member-data) u0)
      (not (is-in-cooldown (get last-claim-at member-data))))
      ERR-COOLDOWN-ACTIVE)
    
    ;; Create claim
    (map-set claims
      { claim-id: claim-id }
      {
        pool-id: pool-id,
        claimant: tx-sender,
        amount: amount,
        evidence-uri: evidence-uri,
        description: description,
        status: CLAIM-STATUS-PENDING,
        votes-for: u0,
        votes-against: u0,
        created-at: stacks-block-height,
        resolved-at: none
      }
    )
    
    ;; Increment claim nonce
    (var-set claim-nonce (+ claim-id u1))
    
    (ok claim-id)
  )
)

;; Vote on a claim
(define-public (vote-on-claim (claim-id uint) (approve bool))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
      (pool-id (get pool-id claim))
      (member-data (unwrap! (map-get? pool-members { pool-id: pool-id, member: tx-sender }) ERR-NOT-MEMBER))
      (existing-vote (map-get? claim-votes { claim-id: claim-id, voter: tx-sender }))
      (voting-power (get stake-amount member-data))
    )
    ;; Validations
    (asserts! (not (var-get paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status claim) CLAIM-STATUS-PENDING) ERR-CLAIM-NOT-PENDING)
    (asserts! (not (is-voting-period-ended (get created-at claim))) ERR-CLAIM-EXPIRED)
    (asserts! (is-none existing-vote) ERR-ALREADY-VOTED)
    (asserts! (get active member-data) ERR-NOT-MEMBER)
    (asserts! (not (is-eq tx-sender (get claimant claim))) ERR-NOT-AUTHORIZED)
    
    ;; Record vote
    (map-set claim-votes
      { claim-id: claim-id, voter: tx-sender }
      {
        vote: approve,
        voting-power: voting-power,
        voted-at: stacks-block-height
      }
    )
    
    ;; Update claim vote counts
    (map-set claims
      { claim-id: claim-id }
      (merge claim {
        votes-for: (if approve 
          (+ (get votes-for claim) voting-power)
          (get votes-for claim)),
        votes-against: (if approve
          (get votes-against claim)
          (+ (get votes-against claim) voting-power))
      })
    )
    
    (ok true)
  )
)

;; Resolve a claim after voting period
(define-public (resolve-claim (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
      (pool-id (get pool-id claim))
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-POOL-NOT-FOUND))
      (member-data (unwrap! (map-get? pool-members { pool-id: pool-id, member: (get claimant claim) }) ERR-NOT-MEMBER))
      (votes-for (get votes-for claim))
      (votes-against (get votes-against claim))
      (approved (> votes-for votes-against))
      (quorum-reached (is-quorum-reached pool-id votes-for votes-against))
    )
    ;; Validations
    (asserts! (not (var-get paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status claim) CLAIM-STATUS-PENDING) ERR-CLAIM-NOT-PENDING)
    (asserts! (is-voting-period-ended (get created-at claim)) ERR-INVALID-VOTE)
    (asserts! quorum-reached ERR-INVALID-VOTE)
    
    ;; Update claim status
    (map-set claims
      { claim-id: claim-id }
      (merge claim {
        status: (if approved CLAIM-STATUS-APPROVED CLAIM-STATUS-REJECTED),
        resolved-at: (some stacks-block-height)
      })
    )
    
    ;; If approved, process payout
    (if approved
      (begin
        ;; Transfer claim amount to claimant
        (try! (as-contract (stx-transfer? (get amount claim) tx-sender (get claimant claim))))
        
        ;; Update member data
        (map-set pool-members
          { pool-id: pool-id, member: (get claimant claim) }
          (merge member-data {
            last-claim-at: stacks-block-height,
            total-claims: (+ (get total-claims member-data) u1)
          })
        )
        
        ;; Update pool totals
        (map-set pools
          { pool-id: pool-id }
          (merge pool {
            total-staked: (- (get total-staked pool) (get amount claim)),
            total-claims-paid: (+ (get total-claims-paid pool) (get amount claim))
          })
        )
        
        ;; Mark claim as paid
        (map-set claims
          { claim-id: claim-id }
          (merge claim { status: CLAIM-STATUS-PAID })
        )
        
        (ok true)
      )
      (ok true)
    )
  )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - ADMIN
;; ============================================================================

;; Pause contract (emergency)
(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set paused true)
    (ok true)
  )
)

;; Unpause contract
(define-public (unpause-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set paused false)
    (ok true)
  )
)

;; Withdraw protocol fees
(define-public (withdraw-protocol-fees (recipient principal))
  (let
    (
      (fees (var-get protocol-fees-collected))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> fees u0) ERR-INVALID-AMOUNT)
    
    (try! (as-contract (stx-transfer? fees tx-sender recipient)))
    (var-set protocol-fees-collected u0)
    
    (ok fees)
  )
)

;; ============================================================================
;; READ-ONLY FUNCTIONS
;; ============================================================================

;; Get pool details
(define-read-only (get-pool (pool-id uint))
  (ok (map-get? pools { pool-id: pool-id }))
)

;; Get member details
(define-read-only (get-member (pool-id uint) (member principal))
  (ok (map-get? pool-members { pool-id: pool-id, member: member }))
)

;; Get claim details
(define-read-only (get-claim (claim-id uint))
  (ok (map-get? claims { claim-id: claim-id }))
)

;; Get vote details
(define-read-only (get-vote (claim-id uint) (voter principal))
  (ok (map-get? claim-votes { claim-id: claim-id, voter: voter }))
)

;; Get contract stats
(define-read-only (get-contract-stats)
  (ok {
    total-pools: (var-get pool-nonce),
    total-claims: (var-get claim-nonce),
    protocol-fees: (var-get protocol-fees-collected),
    paused: (var-get paused)
  })
)

;; Check if member can submit claim
(define-read-only (can-submit-claim (pool-id uint) (member principal))
  (match (map-get? pool-members { pool-id: pool-id, member: member })
    member-data
    (ok (and
      (get active member-data)
      (or 
        (is-eq (get last-claim-at member-data) u0)
        (not (is-in-cooldown (get last-claim-at member-data))))))
    (ok false)
  )
)

;; Get member voting power
(define-read-only (get-member-voting-power (pool-id uint) (member principal))
  (ok (get-voting-power pool-id member))
)