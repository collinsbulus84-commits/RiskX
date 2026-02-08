;; RiskX - Blockchain Risk Marketplace Smart Contract
;; A decentralized insurance derivatives marketplace enabling users to trade risk exposure

;; ========================================
;; CONSTANTS
;; ========================================

;; Error codes
(define-constant ERR-NOT-FOUND (err u404))
(define-constant ERR-UNAUTHORIZED (err u401))
(define-constant ERR-INVALID-AMOUNT (err u400))
(define-constant ERR-INSUFFICIENT-FUNDS (err u402))
(define-constant ERR-POOL-INACTIVE (err u403))
(define-constant ERR-CLAIM-NOT-FOUND (err u405))
(define-constant ERR-CLAIM-ALREADY-VALIDATED (err u406))
(define-constant ERR-COVERAGE-EXPIRED (err u407))
(define-constant ERR-INVALID-POOL (err u408))
(define-constant ERR-MINIMUM-BACKING (err u409))
(define-constant ERR-POOL-FULL (err u410))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant CLAIM-VALIDATION-BLOCKS u144) ;; ~24 hours
(define-constant MIN-POOL-DURATION u1008) ;; ~1 week
(define-constant MAX-POOL-DURATION u262800) ;; ~50 weeks
(define-constant PLATFORM-FEE-RATE u100) ;; 1% (in basis points)
(define-constant MIN-COVERAGE-AMOUNT u1000) ;; Minimum 10 STX
(define-constant MAX-PREMIUM-RATE u2000) ;; Maximum 20% premium rate

;; ========================================
;; DATA VARIABLES
;; ========================================

;; Global counters
(define-data-var next-pool-id uint u1)
(define-data-var next-claim-id uint u1)
(define-data-var next-position-id uint u1)

;; Platform statistics
(define-data-var total-pools-created uint u0)
(define-data-var total-coverage-sold uint u0)
(define-data-var total-claims-filed uint u0)
(define-data-var total-platform-fees uint u0)

;; ========================================
;; DATA MAPS
;; ========================================

;; Risk pool data structure
(define-map risk-pools
  { pool-id: uint }
  {
    creator: principal,
    name: (string-ascii 64),
    max-coverage: uint,
    premium-rate: uint, ;; in basis points (100 = 1%)
    creation-block: uint,
    duration-blocks: uint,
    minimum-backing: uint,
    total-backing: uint,
    total-coverage-sold: uint,
    active: bool,
    claims-paid: uint
  }
)

;; User coverage positions
(define-map coverage-positions
  { position-id: uint }
  {
    pool-id: uint,
    holder: principal,
    coverage-amount: uint,
    premium-paid: uint,
    purchase-block: uint,
    active: bool
  }
)

;; Liquidity provider positions
(define-map liquidity-positions
  { provider: principal, pool-id: uint }
  {
    amount-provided: uint,
    entry-block: uint,
    rewards-earned: uint
  }
)

;; Claims data
(define-map claims
  { claim-id: uint }
  {
    position-id: uint,
    claimant: principal,
    amount: uint,
    description: (string-ascii 256),
    submission-block: uint,
    validation-block: uint,
    status: (string-ascii 16), ;; "pending", "approved", "rejected", "paid"
    validators: (list 10 principal),
    approval-count: uint
  }
)

;; User position tracking
(define-map user-positions
  { user: principal }
  { coverage-positions: (list 20 uint), liquidity-pools: (list 10 uint) }
)

;; Pool liquidity tracking
(define-map pool-liquidity
  { pool-id: uint }
  { available-liquidity: uint, reserved-for-claims: uint }
)

;; ========================================
;; PUBLIC FUNCTIONS
;; ========================================

;; Create a new risk pool
(define-public (create-risk-pool
  (name (string-ascii 64))
  (max-coverage uint)
  (premium-rate uint)
  (duration-blocks uint)
  (minimum-backing uint)
)
  (let (
    (pool-id (var-get next-pool-id))
    (current-block stacks-block-height)
  )
    ;; Validate inputs
    (asserts! (> max-coverage u0) ERR-INVALID-AMOUNT)
    (asserts! (<= premium-rate MAX-PREMIUM-RATE) ERR-INVALID-AMOUNT)
    (asserts! (>= duration-blocks MIN-POOL-DURATION) ERR-INVALID-AMOUNT)
    (asserts! (<= duration-blocks MAX-POOL-DURATION) ERR-INVALID-AMOUNT)
    (asserts! (> minimum-backing u0) ERR-INVALID-AMOUNT)
    
    ;; Create the pool
    (map-set risk-pools
      { pool-id: pool-id }
      {
        creator: tx-sender,
        name: name,
        max-coverage: max-coverage,
        premium-rate: premium-rate,
        creation-block: current-block,
        duration-blocks: duration-blocks,
        minimum-backing: minimum-backing,
        total-backing: u0,
        total-coverage-sold: u0,
        active: true,
        claims-paid: u0
      }
    )
    
    ;; Initialize pool liquidity
    (map-set pool-liquidity
      { pool-id: pool-id }
      { available-liquidity: u0, reserved-for-claims: u0 }
    )
    
    ;; Update counters
    (var-set next-pool-id (+ pool-id u1))
    (var-set total-pools-created (+ (var-get total-pools-created) u1))
    
    (ok pool-id)
  )
)

;; Provide liquidity to a risk pool
(define-public (provide-liquidity (pool-id uint) (amount uint))
  (let (
    (pool (unwrap! (map-get? risk-pools { pool-id: pool-id }) ERR-NOT-FOUND))
    (current-liquidity (default-to { available-liquidity: u0, reserved-for-claims: u0 }
      (map-get? pool-liquidity { pool-id: pool-id })))
    (current-position (default-to { amount-provided: u0, entry-block: u0, rewards-earned: u0 }
      (map-get? liquidity-positions { provider: tx-sender, pool-id: pool-id })))
  )
    ;; Validate pool is active and amount is valid
    (asserts! (get active pool) ERR-POOL-INACTIVE)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    ;; Transfer STX from user
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update liquidity position
    (map-set liquidity-positions
      { provider: tx-sender, pool-id: pool-id }
      {
        amount-provided: (+ (get amount-provided current-position) amount),
        entry-block: (if (is-eq (get amount-provided current-position) u0)
          stacks-block-height
          (get entry-block current-position)
        ),
        rewards-earned: (get rewards-earned current-position)
      }
    )
    
    ;; Update pool liquidity
    (map-set pool-liquidity
      { pool-id: pool-id }
      {
        available-liquidity: (+ (get available-liquidity current-liquidity) amount),
        reserved-for-claims: (get reserved-for-claims current-liquidity)
      }
    )
    
    ;; Update pool backing
    (map-set risk-pools
      { pool-id: pool-id }
      (merge pool { total-backing: (+ (get total-backing pool) amount) })
    )
    
    (ok true)
  )
)

;; Purchase coverage from a risk pool
(define-public (purchase-coverage (pool-id uint) (coverage-amount uint))
  (let (
    (pool (unwrap! (map-get? risk-pools { pool-id: pool-id }) ERR-NOT-FOUND))
    (position-id (var-get next-position-id))
    (premium (try! (calculate-premium pool-id coverage-amount)))
    (platform-fee (/ (* premium PLATFORM-FEE-RATE) u10000))
    (net-premium (- premium platform-fee))
    (pool-liquidity-data (unwrap! (map-get? pool-liquidity { pool-id: pool-id }) ERR-NOT-FOUND))
  )
    ;; Validate pool and coverage
    (asserts! (get active pool) ERR-POOL-INACTIVE)
    (asserts! (>= coverage-amount MIN-COVERAGE-AMOUNT) ERR-INVALID-AMOUNT)
    (asserts! (<= (+ (get total-coverage-sold pool) coverage-amount) (get max-coverage pool)) ERR-POOL-FULL)
    (asserts! (< stacks-block-height (+ (get creation-block pool) (get duration-blocks pool))) ERR-COVERAGE-EXPIRED)
    (asserts! (>= (get total-backing pool) (get minimum-backing pool)) ERR-MINIMUM-BACKING)
    
    ;; Transfer premium from user
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    
    ;; Create coverage position
    (map-set coverage-positions
      { position-id: position-id }
      {
        pool-id: pool-id,
        holder: tx-sender,
        coverage-amount: coverage-amount,
        premium-paid: premium,
        purchase-block: stacks-block-height,
        active: true
      }
    )
    
    ;; Update pool data
    (map-set risk-pools
      { pool-id: pool-id }
      (merge pool { total-coverage-sold: (+ (get total-coverage-sold pool) coverage-amount) })
    )
    
    ;; Reserve liquidity for potential claims
    (map-set pool-liquidity
      { pool-id: pool-id }
      {
        available-liquidity: (+ (get available-liquidity pool-liquidity-data) net-premium),
        reserved-for-claims: (+ (get reserved-for-claims pool-liquidity-data) coverage-amount)
      }
    )
    
    ;; Update user positions
    (let (
      (user-pos (default-to { coverage-positions: (list), liquidity-pools: (list) }
        (map-get? user-positions { user: tx-sender })))
    )
      (map-set user-positions
        { user: tx-sender }
        {
          coverage-positions: (unwrap! (as-max-len? 
            (append (get coverage-positions user-pos) position-id) u20) ERR-INVALID-AMOUNT),
          liquidity-pools: (get liquidity-pools user-pos)
        }
      )
    )
    
    ;; Update counters
    (var-set next-position-id (+ position-id u1))
    (var-set total-coverage-sold (+ (var-get total-coverage-sold) coverage-amount))
    (var-set total-platform-fees (+ (var-get total-platform-fees) platform-fee))
    
    (ok position-id)
  )
)

;; File a claim against coverage
(define-public (file-claim 
  (position-id uint) 
  (amount uint) 
  (description (string-ascii 256))
)
  (let (
    (position (unwrap! (map-get? coverage-positions { position-id: position-id }) ERR-NOT-FOUND))
    (claim-id (var-get next-claim-id))
    (pool (unwrap! (map-get? risk-pools { pool-id: (get pool-id position) }) ERR-NOT-FOUND))
  )
    ;; Validate claim
    (asserts! (is-eq tx-sender (get holder position)) ERR-UNAUTHORIZED)
    (asserts! (get active position) ERR-INVALID-AMOUNT)
    (asserts! (<= amount (get coverage-amount position)) ERR-INVALID-AMOUNT)
    (asserts! (< stacks-block-height (+ (get purchase-block position) (get duration-blocks pool))) ERR-COVERAGE-EXPIRED)
    
    ;; Create claim
    (map-set claims
      { claim-id: claim-id }
      {
        position-id: position-id,
        claimant: tx-sender,
        amount: amount,
        description: description,
        submission-block: stacks-block-height,
        validation-block: (+ stacks-block-height CLAIM-VALIDATION-BLOCKS),
        status: "pending",
        validators: (list),
        approval-count: u0
      }
    )
    
    ;; Update counters
    (var-set next-claim-id (+ claim-id u1))
    (var-set total-claims-filed (+ (var-get total-claims-filed) u1))
    
    (ok claim-id)
  )
)

;; Validate a claim (community consensus)
(define-public (validate-claim (claim-id uint) (approve bool))
  (let (
    (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
    (validators (get validators claim))
    (approval-count (get approval-count claim))
  )
    ;; Validate claim is pending and within validation period
    (asserts! (is-eq (get status claim) "pending") ERR-CLAIM-ALREADY-VALIDATED)
    (asserts! (< stacks-block-height (get validation-block claim)) ERR-COVERAGE-EXPIRED)
    (asserts! (is-none (index-of validators tx-sender)) ERR-UNAUTHORIZED)
    
    ;; Add validator
    (let (
      (new-validators (unwrap! (as-max-len? (append validators tx-sender) u10) ERR-INVALID-AMOUNT))
      (new-approval-count (if approve (+ approval-count u1) approval-count))
    )
      (map-set claims
        { claim-id: claim-id }
        (merge claim {
          validators: new-validators,
          approval-count: new-approval-count
        })
      )
      
      ;; Auto-approve if majority consensus reached
      (if (>= new-approval-count u3) ;; Require at least 3 approvals
        (begin
          (try! (process-approved-claim claim-id))
          (ok "approved")
        )
        (ok "validated")
      )
    )
  )
)

;; Withdraw liquidity from a pool
(define-public (withdraw-liquidity (pool-id uint) (amount uint))
  (let (
    (pool (unwrap! (map-get? risk-pools { pool-id: pool-id }) ERR-NOT-FOUND))
    (position (unwrap! (map-get? liquidity-positions { provider: tx-sender, pool-id: pool-id }) ERR-NOT-FOUND))
    (pool-liquidity-data (unwrap! (map-get? pool-liquidity { pool-id: pool-id }) ERR-NOT-FOUND))
  )
    ;; Validate withdrawal
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= amount (get amount-provided position)) ERR-INSUFFICIENT-FUNDS)
    (asserts! (<= amount (get available-liquidity pool-liquidity-data)) ERR-INSUFFICIENT-FUNDS)
    
    ;; Transfer STX back to user
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    
    ;; Update position
    (map-set liquidity-positions
      { provider: tx-sender, pool-id: pool-id }
      (merge position { amount-provided: (- (get amount-provided position) amount) })
    )
    
    ;; Update pool liquidity
    (map-set pool-liquidity
      { pool-id: pool-id }
      (merge pool-liquidity-data { available-liquidity: (- (get available-liquidity pool-liquidity-data) amount) })
    )
    
    ;; Update pool backing
    (map-set risk-pools
      { pool-id: pool-id }
      (merge pool { total-backing: (- (get total-backing pool) amount) })
    )
    
    (ok true)
  )
)

;; ========================================
;; READ-ONLY FUNCTIONS
;; ========================================

;; Calculate premium for coverage amount
(define-read-only (calculate-premium (pool-id uint) (coverage-amount uint))
  (match (map-get? risk-pools { pool-id: pool-id })
    pool
    (let (
      (base-premium (/ (* coverage-amount (get premium-rate pool)) u10000))
      (utilization-rate (if (> (get max-coverage pool) u0)
        (/ (* (get total-coverage-sold pool) u10000) (get max-coverage pool))
        u0
      ))
      (utilization-multiplier (+ u10000 (/ (* utilization-rate u5000) u10000))) ;; Max 50% increase
      (final-premium (/ (* base-premium utilization-multiplier) u10000))
    )
      (ok final-premium)
    )
    ERR-NOT-FOUND
  )
)

;; Get pool information
(define-read-only (get-pool-info (pool-id uint))
  (map-get? risk-pools { pool-id: pool-id })
)

;; Get pool liquidity information
(define-read-only (get-pool-liquidity (pool-id uint))
  (map-get? pool-liquidity { pool-id: pool-id })
)

;; Get coverage position information
(define-read-only (get-coverage-position (position-id uint))
  (map-get? coverage-positions { position-id: position-id })
)

;; Get liquidity position information
(define-read-only (get-liquidity-position (provider principal) (pool-id uint))
  (map-get? liquidity-positions { provider: provider, pool-id: pool-id })
)

;; Get claim information
(define-read-only (get-claim-info (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

;; Get user positions
(define-read-only (get-user-positions (user principal))
  (map-get? user-positions { user: user })
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-pools: (var-get total-pools-created),
    total-coverage-sold: (var-get total-coverage-sold),
    total-claims: (var-get total-claims-filed),
    total-fees: (var-get total-platform-fees)
  }
)

;; Check if pool is active and accepting coverage
(define-read-only (is-pool-active (pool-id uint))
  (match (map-get? risk-pools { pool-id: pool-id })
    pool
    (and 
      (get active pool)
      (< stacks-block-height (+ (get creation-block pool) (get duration-blocks pool)))
      (>= (get total-backing pool) (get minimum-backing pool))
    )
    false
  )
)

;; ========================================
;; PRIVATE FUNCTIONS
;; ========================================

;; Process an approved claim
(define-private (process-approved-claim (claim-id uint))
  (let (
    (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
    (position (unwrap! (map-get? coverage-positions { position-id: (get position-id claim) }) ERR-NOT-FOUND))
    (pool-id (get pool-id position))
    (pool (unwrap! (map-get? risk-pools { pool-id: pool-id }) ERR-NOT-FOUND))
    (pool-liquidity-data (unwrap! (map-get? pool-liquidity { pool-id: pool-id }) ERR-NOT-FOUND))
  )
    ;; Validate claim can be paid
    (asserts! (>= (get available-liquidity pool-liquidity-data) (get amount claim)) ERR-INSUFFICIENT-FUNDS)
    
    ;; Transfer claim amount to claimant
    (try! (as-contract (stx-transfer? (get amount claim) tx-sender (get claimant claim))))
    
    ;; Update claim status
    (map-set claims
      { claim-id: claim-id }
      (merge claim { status: "paid" })
    )
    
    ;; Update pool liquidity
    (map-set pool-liquidity
      { pool-id: pool-id }
      {
        available-liquidity: (- (get available-liquidity pool-liquidity-data) (get amount claim)),
        reserved-for-claims: (- (get reserved-for-claims pool-liquidity-data) (get coverage-amount position))
      }
    )
    
    ;; Update pool claims paid
    (map-set risk-pools
      { pool-id: pool-id }
      (merge pool { claims-paid: (+ (get claims-paid pool) (get amount claim)) })
    )
    
    ;; Deactivate coverage position
    (map-set coverage-positions
      { position-id: (get position-id claim) }
      (merge position { active: false })
    )
    
    (ok true)
  )
)

