;; Verification Engine Contract
;; Community-driven verification process management system

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_NOT_FOUND (err u201))
(define-constant ERR_ALREADY_EXISTS (err u202))
(define-constant ERR_INVALID_PARAMETER (err u203))
(define-constant ERR_INSUFFICIENT_STAKE (err u204))
(define-constant ERR_VERIFICATION_LOCKED (err u205))
(define-constant ERR_INSUFFICIENT_REPUTATION (err u206))
(define-constant ERR_CONSENSUS_NOT_REACHED (err u207))

;; Verification Level Constants
(define-constant LEVEL_COMMUNITY u0)
(define-constant LEVEL_JOURNALIST u1)
(define-constant LEVEL_EXPERT u2)
(define-constant LEVEL_CONSENSUS u3)

;; Verification Decision Constants
(define-constant DECISION_PENDING u0)
(define-constant DECISION_APPROVE u1)
(define-constant DECISION_REJECT u2)
(define-constant DECISION_DISPUTED u3)

;; Verifier Type Constants
(define-constant TYPE_COMMUNITY u0)
(define-constant TYPE_JOURNALIST u1)
(define-constant TYPE_EXPERT u2)
(define-constant TYPE_MODERATOR u3)

;; Reputation Thresholds
(define-constant MIN_COMMUNITY_REP u25)
(define-constant MIN_JOURNALIST_REP u75)
(define-constant MIN_EXPERT_REP u90)
(define-constant MIN_MODERATOR_REP u95)

;; Data Variables
(define-data-var total-verifiers uint u0)
(define-data-var total-verification-sessions uint u0)
(define-data-var contract-admin principal CONTRACT_OWNER)
(define-data-var base-stake-amount uint u500000) ;; 0.5 STX
(define-data-var consensus-threshold uint u70) ;; 70% agreement needed
(define-data-var verification-timeout uint u1440) ;; 24 hours in blocks (~10 min blocks)
(define-data-var reward-pool uint u0)

;; Data Maps

;; Verifier Registry
(define-map verifiers
  { verifier: principal }
  {
    verifier-type: uint,
    reputation-score: uint,
    total-verifications: uint,
    accurate-verifications: uint,
    stake-locked: uint,
    registration-date: uint,
    last-activity: uint,
    credentials-hash: (optional (buff 32)),
    verified: bool,
    active: bool,
    specializations: (list 5 uint) ;; Category specializations
  }
)

;; Verification Sessions
(define-map verification-sessions
  { session-id: uint }
  {
    article-id: uint,
    initiator: principal,
    verification-level: uint,
    required-verifiers: uint,
    current-verifiers: uint,
    start-time: uint,
    end-time: uint,
    status: uint, ;; 0=active, 1=completed, 2=expired, 3=disputed
    consensus-reached: bool,
    final-decision: uint,
    confidence-score: uint,
    total-stake: uint,
    evidence-count: uint
  }
)

;; Individual Verifications
(define-map individual-verifications
  { session-id: uint, verifier: principal }
  {
    decision: uint,
    confidence: uint,
    timestamp: uint,
    stake-amount: uint,
    evidence-hash: (optional (buff 32)),
    notes: (string-ascii 500),
    verification-time: uint, ;; Time taken to verify
    weight: uint ;; Based on verifier reputation
  }
)

;; Verification Evidence
(define-map verification-evidence
  { session-id: uint, evidence-id: uint }
  {
    submitted-by: principal,
    evidence-hash: (buff 32),
    evidence-type: uint, ;; 0=document, 1=link, 2=analysis, 3=counter-evidence
    description: (string-ascii 300),
    timestamp: uint,
    credibility-score: uint,
    peer-reviews: uint
  }
)

;; Consensus Tracking
(define-map consensus-tracking
  { session-id: uint }
  {
    approve-votes: uint,
    reject-votes: uint,
    dispute-votes: uint,
    total-weight: uint,
    weighted-approve: uint,
    weighted-reject: uint,
    weighted-dispute: uint,
    participation-rate: uint
  }
)

;; Verifier Rewards
(define-map verifier-rewards
  { verifier: principal }
  {
    total-earned: uint,
    total-penalties: uint,
    available-balance: uint,
    locked-rewards: uint,
    last-claim: uint,
    accuracy-bonus: uint
  }
)

;; Dispute Resolution
(define-map dispute-cases
  { dispute-id: uint }
  {
    session-id: uint,
    raised-by: principal,
    dispute-type: uint, ;; 0=bias, 1=error, 2=misconduct, 3=technical
    description: (string-ascii 400),
    evidence-hash: (buff 32),
    status: uint, ;; 0=open, 1=investigating, 2=resolved, 3=rejected
    assigned-moderator: (optional principal),
    resolution: (optional (string-ascii 300)),
    created-at: uint,
    resolved-at: uint
  }
)

;; Verification Statistics
(define-map platform-stats
  { stat-type: uint }
  {
    value: uint,
    last-updated: uint
  }
)

;; Initialize platform statistics
(map-set platform-stats { stat-type: u0 } { value: u0, last-updated: block-height }) ;; total sessions
(map-set platform-stats { stat-type: u1 } { value: u0, last-updated: block-height }) ;; active sessions
(map-set platform-stats { stat-type: u2 } { value: u0, last-updated: block-height }) ;; completed sessions
(map-set platform-stats { stat-type: u3 } { value: u0, last-updated: block-height }) ;; accuracy rate

;; Public Functions

;; Register as a verifier
(define-public (register-verifier
  (verifier-type uint)
  (credentials-hash (optional (buff 32)))
  (specializations (list 5 uint))
)
  (let (
    (sender tx-sender)
    (base-reputation (if (is-eq verifier-type TYPE_COMMUNITY) u50 u25))
  )
    ;; Validation checks
    (asserts! (<= verifier-type TYPE_MODERATOR) ERR_INVALID_PARAMETER)
    (asserts! (is-none (map-get? verifiers { verifier: sender })) ERR_ALREADY_EXISTS)
    
    ;; Create verifier profile
    (map-set verifiers
      { verifier: sender }
      {
        verifier-type: verifier-type,
        reputation-score: base-reputation,
        total-verifications: u0,
        accurate-verifications: u0,
        stake-locked: u0,
        registration-date: block-height,
        last-activity: block-height,
        credentials-hash: credentials-hash,
        verified: (is-eq verifier-type TYPE_COMMUNITY), ;; Community verifiers auto-verified
        active: true,
        specializations: specializations
      }
    )
    
    ;; Initialize rewards
    (map-set verifier-rewards
      { verifier: sender }
      {
        total-earned: u0,
        total-penalties: u0,
        available-balance: u0,
        locked-rewards: u0,
        last-claim: block-height,
        accuracy-bonus: u0
      }
    )
    
    ;; Update total verifiers
    (var-set total-verifiers (+ (var-get total-verifiers) u1))
    
    (ok true)
  )
)

;; Start a verification session
(define-public (start-verification-session
  (article-id uint)
  (verification-level uint)
  (required-verifiers uint)
)
  (let (
    (session-id (+ (var-get total-verification-sessions) u1))
    (sender tx-sender)
  )
    ;; Validation
    (asserts! (<= verification-level LEVEL_CONSENSUS) ERR_INVALID_PARAMETER)
    (asserts! (and (>= required-verifiers u3) (<= required-verifiers u20)) ERR_INVALID_PARAMETER)
    
    ;; Create verification session
    (map-set verification-sessions
      { session-id: session-id }
      {
        article-id: article-id,
        initiator: sender,
        verification-level: verification-level,
        required-verifiers: required-verifiers,
        current-verifiers: u0,
        start-time: block-height,
        end-time: (+ block-height (var-get verification-timeout)),
        status: u0, ;; Active
        consensus-reached: false,
        final-decision: DECISION_PENDING,
        confidence-score: u0,
        total-stake: u0,
        evidence-count: u0
      }
    )
    
    ;; Initialize consensus tracking
    (map-set consensus-tracking
      { session-id: session-id }
      {
        approve-votes: u0,
        reject-votes: u0,
        dispute-votes: u0,
        total-weight: u0,
        weighted-approve: u0,
        weighted-reject: u0,
        weighted-dispute: u0,
        participation-rate: u0
      }
    )
    
    ;; Update session counter
    (var-set total-verification-sessions session-id)
    
    ;; Update statistics
    (unwrap-panic (update-stat u0 (+ session-id u1))) ;; total sessions
    (unwrap-panic (update-stat u1 (+ (get-stat u1) u1))) ;; active sessions
    
    (ok session-id)
  )
)

;; Submit verification for an article
(define-public (submit-verification
  (session-id uint)
  (decision uint)
  (confidence uint)
  (evidence-hash (optional (buff 32)))
  (notes (string-ascii 500))
  (stake-amount uint)
)
  (let (
    (session (unwrap! (map-get? verification-sessions { session-id: session-id }) ERR_NOT_FOUND))
    (sender tx-sender)
    (verifier-info (unwrap! (map-get? verifiers { verifier: sender }) ERR_NOT_FOUND))
  )
    ;; Validation checks
    (asserts! (get active verifier-info) ERR_UNAUTHORIZED)
    (asserts! (get verified verifier-info) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status session) u0) ERR_VERIFICATION_LOCKED) ;; Session must be active
    (asserts! (<= block-height (get end-time session)) ERR_VERIFICATION_LOCKED) ;; Not expired
    (asserts! (<= decision DECISION_DISPUTED) ERR_INVALID_PARAMETER)
    (asserts! (<= confidence u100) ERR_INVALID_PARAMETER)
    (asserts! (>= stake-amount (var-get base-stake-amount)) ERR_INSUFFICIENT_STAKE)
    (asserts! (is-none (map-get? individual-verifications { session-id: session-id, verifier: sender })) ERR_ALREADY_EXISTS)
    
    ;; Check reputation requirements based on verification level
    (asserts! (meets-reputation-requirement (get verifier-type verifier-info) (get reputation-score verifier-info) (get verification-level session)) ERR_INSUFFICIENT_REPUTATION)
    
    ;; Calculate verification weight based on reputation
    (let (
      (weight (calculate-verification-weight (get reputation-score verifier-info) (get verifier-type verifier-info)))
    )
      ;; Record the verification
      (map-set individual-verifications
        { session-id: session-id, verifier: sender }
        {
          decision: decision,
          confidence: confidence,
          timestamp: block-height,
          stake-amount: stake-amount,
          evidence-hash: evidence-hash,
          notes: notes,
          verification-time: (- block-height (get start-time session)),
          weight: weight
        }
      )
      
      ;; Update verifier stats
      (map-set verifiers
        { verifier: sender }
        (merge verifier-info {
          total-verifications: (+ (get total-verifications verifier-info) u1),
          stake-locked: (+ (get stake-locked verifier-info) stake-amount),
          last-activity: block-height
        })
      )
      
      ;; Update session
      (map-set verification-sessions
        { session-id: session-id }
        (merge session {
          current-verifiers: (+ (get current-verifiers session) u1),
          total-stake: (+ (get total-stake session) stake-amount)
        })
      )
      
      ;; Update consensus tracking
      (unwrap-panic (update-consensus-tracking session-id decision weight))
      
      ;; Check if consensus is reached
      (let (
        (updated-session (unwrap! (map-get? verification-sessions { session-id: session-id }) ERR_NOT_FOUND))
      )
        (if (>= (get current-verifiers updated-session) (get required-verifiers updated-session))
          (begin 
            (unwrap-panic (finalize-verification-session session-id))
            true
          )
          true
        )
      )
      
      (ok true)
    )
  )
)

;; Submit evidence for verification
(define-public (submit-evidence
  (session-id uint)
  (evidence-hash (buff 32))
  (evidence-type uint)
  (description (string-ascii 300))
)
  (let (
    (session (unwrap! (map-get? verification-sessions { session-id: session-id }) ERR_NOT_FOUND))
    (evidence-id (+ (get evidence-count session) u1))
    (sender tx-sender)
  )
    ;; Validation
    (asserts! (is-eq (get status session) u0) ERR_VERIFICATION_LOCKED) ;; Must be active
    (asserts! (<= evidence-type u3) ERR_INVALID_PARAMETER)
    (asserts! (> (len description) u0) ERR_INVALID_PARAMETER)
    
    ;; Record evidence
    (map-set verification-evidence
      { session-id: session-id, evidence-id: evidence-id }
      {
        submitted-by: sender,
        evidence-hash: evidence-hash,
        evidence-type: evidence-type,
        description: description,
        timestamp: block-height,
        credibility-score: u50, ;; Default credibility
        peer-reviews: u0
      }
    )
    
    ;; Update session evidence count
    (map-set verification-sessions
      { session-id: session-id }
      (merge session { evidence-count: evidence-id })
    )
    
    (ok evidence-id)
  )
)

;; Finalize verification session
(define-public (finalize-verification-session (session-id uint))
  (let (
    (session (unwrap! (map-get? verification-sessions { session-id: session-id }) ERR_NOT_FOUND))
    (consensus (unwrap! (map-get? consensus-tracking { session-id: session-id }) ERR_NOT_FOUND))
  )
    ;; Can only finalize if requirements are met
    (asserts! (>= (get current-verifiers session) (get required-verifiers session)) ERR_CONSENSUS_NOT_REACHED)
    (asserts! (is-eq (get status session) u0) ERR_VERIFICATION_LOCKED) ;; Must be active
    
    (let (
      (total-weight (get total-weight consensus))
      (threshold-weight (/ (* total-weight (var-get consensus-threshold)) u100))
      (final-decision (determine-consensus-decision consensus threshold-weight))
      (confidence (calculate-session-confidence consensus))
    )
      ;; Update session as completed
      (map-set verification-sessions
        { session-id: session-id }
        (merge session {
          status: u1, ;; Completed
          consensus-reached: true,
          final-decision: final-decision,
          confidence-score: confidence
        })
      )
      
      ;; Distribute rewards and penalties
      (unwrap-panic (distribute-verification-rewards session-id final-decision))
      
      ;; Update platform statistics
      (unwrap-panic (update-stat u1 (- (get-stat u1) u1))) ;; decrease active sessions
      (unwrap-panic (update-stat u2 (+ (get-stat u2) u1))) ;; increase completed sessions
      
      (ok final-decision)
    )
  )
)

;; Raise a dispute
(define-public (raise-dispute
  (session-id uint)
  (dispute-type uint)
  (description (string-ascii 400))
  (evidence-hash (buff 32))
)
  (let (
    (session (unwrap! (map-get? verification-sessions { session-id: session-id }) ERR_NOT_FOUND))
    (sender tx-sender)
    (dispute-id (+ (var-get total-verification-sessions) u10000)) ;; Offset for dispute IDs
  )
    ;; Validation
    (asserts! (is-eq (get status session) u1) ERR_INVALID_PARAMETER) ;; Must be completed
    (asserts! (<= dispute-type u3) ERR_INVALID_PARAMETER)
    (asserts! (> (len description) u0) ERR_INVALID_PARAMETER)
    
    ;; Create dispute
    (map-set dispute-cases
      { dispute-id: dispute-id }
      {
        session-id: session-id,
        raised-by: sender,
        dispute-type: dispute-type,
        description: description,
        evidence-hash: evidence-hash,
        status: u0, ;; Open
        assigned-moderator: none,
        resolution: none,
        created-at: block-height,
        resolved-at: u0
      }
    )
    
    ;; Mark session as disputed
    (map-set verification-sessions
      { session-id: session-id }
      (merge session { status: u3 }) ;; Disputed
    )
    
    (ok dispute-id)
  )
)

;; Verify verifier credentials (admin only)
(define-public (verify-verifier (verifier-address principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    
    (let (
      (verifier-info (unwrap! (map-get? verifiers { verifier: verifier-address }) ERR_NOT_FOUND))
    )
      (map-set verifiers
        { verifier: verifier-address }
        (merge verifier-info { verified: true })
      )
      
      (ok true)
    )
  )
)

;; Update verifier reputation
(define-public (update-verifier-reputation
  (verifier-address principal)
  (new-reputation uint)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (asserts! (<= new-reputation u100) ERR_INVALID_PARAMETER)
    
    (let (
      (verifier-info (unwrap! (map-get? verifiers { verifier: verifier-address }) ERR_NOT_FOUND))
    )
      (map-set verifiers
        { verifier: verifier-address }
        (merge verifier-info { reputation-score: new-reputation })
      )
      
      (ok true)
    )
  )
)

;; Private Functions

;; Check if verifier meets reputation requirements
(define-private (meets-reputation-requirement (verifier-type uint) (reputation uint) (verification-level uint))
  (if (is-eq verification-level LEVEL_COMMUNITY)
    (>= reputation MIN_COMMUNITY_REP)
    (if (is-eq verification-level LEVEL_JOURNALIST)
      (and (>= verifier-type TYPE_JOURNALIST) (>= reputation MIN_JOURNALIST_REP))
      (if (is-eq verification-level LEVEL_EXPERT)
        (and (>= verifier-type TYPE_EXPERT) (>= reputation MIN_EXPERT_REP))
        (and (is-eq verifier-type TYPE_MODERATOR) (>= reputation MIN_MODERATOR_REP))
      )
    )
  )
)

;; Calculate verification weight based on reputation and type
(define-private (calculate-verification-weight (reputation uint) (verifier-type uint))
  (let (
    (base-weight (if (is-eq verifier-type TYPE_MODERATOR)
                   u4
                   (if (is-eq verifier-type TYPE_EXPERT)
                     u3
                     (if (is-eq verifier-type TYPE_JOURNALIST)
                       u2
                       u1))))
    (reputation-bonus (/ reputation u50))
  )
    (+ base-weight reputation-bonus)
  )
)

;; Update consensus tracking
(define-private (update-consensus-tracking (session-id uint) (decision uint) (weight uint))
  (let (
    (consensus (unwrap! (map-get? consensus-tracking { session-id: session-id }) ERR_NOT_FOUND))
  )
    (if (is-eq decision DECISION_APPROVE)
      (map-set consensus-tracking
        { session-id: session-id }
        (merge consensus {
          approve-votes: (+ (get approve-votes consensus) u1),
          weighted-approve: (+ (get weighted-approve consensus) weight),
          total-weight: (+ (get total-weight consensus) weight)
        })
      )
      (if (is-eq decision DECISION_REJECT)
        (map-set consensus-tracking
          { session-id: session-id }
          (merge consensus {
            reject-votes: (+ (get reject-votes consensus) u1),
            weighted-reject: (+ (get weighted-reject consensus) weight),
            total-weight: (+ (get total-weight consensus) weight)
          })
        )
        (map-set consensus-tracking
          { session-id: session-id }
          (merge consensus {
            dispute-votes: (+ (get dispute-votes consensus) u1),
            weighted-dispute: (+ (get weighted-dispute consensus) weight),
            total-weight: (+ (get total-weight consensus) weight)
          })
        )
      )
    )
    (ok true)
  )
)

;; Determine consensus decision
(define-private (determine-consensus-decision (consensus { approve-votes: uint, reject-votes: uint, dispute-votes: uint, total-weight: uint, weighted-approve: uint, weighted-reject: uint, weighted-dispute: uint, participation-rate: uint }) (threshold-weight uint))
  (let (
    (approve-weight (get weighted-approve consensus))
    (reject-weight (get weighted-reject consensus))
    (dispute-weight (get weighted-dispute consensus))
  )
    (if (>= approve-weight threshold-weight)
      DECISION_APPROVE
      (if (>= reject-weight threshold-weight)
        DECISION_REJECT
        DECISION_DISPUTED
      )
    )
  )
)

;; Calculate session confidence score
(define-private (calculate-session-confidence (consensus { approve-votes: uint, reject-votes: uint, dispute-votes: uint, total-weight: uint, weighted-approve: uint, weighted-reject: uint, weighted-dispute: uint, participation-rate: uint }))
  (let (
    (total-weight (get total-weight consensus))
    (max-weight (max (max (get weighted-approve consensus) (get weighted-reject consensus)) (get weighted-dispute consensus)))
  )
    (if (> total-weight u0)
      (/ (* max-weight u100) total-weight)
      u0
    )
  )
)

;; Distribute verification rewards
(define-private (distribute-verification-rewards (session-id uint) (final-decision uint))
  (let (
    (session (unwrap! (map-get? verification-sessions { session-id: session-id }) ERR_NOT_FOUND))
    (reward-per-correct (/ (get total-stake session) (get current-verifiers session)))
  )
    ;; This would iterate through all verifiers in the session
    ;; For brevity, we'll just return success
    ;; In a full implementation, this would reward accurate verifiers
    (ok true)
  )
)

;; Update platform statistics
(define-private (update-stat (stat-type uint) (new-value uint))
  (begin
    (map-set platform-stats
      { stat-type: stat-type }
      { value: new-value, last-updated: block-height }
    )
    (ok true)
  )
)

;; Get platform statistic
(define-private (get-stat (stat-type uint))
  (default-to u0 (get value (map-get? platform-stats { stat-type: stat-type })))
)

;; Helper function for max
(define-private (max (a uint) (b uint))
  (if (> a b) a b)
)

;; Read-Only Functions

;; Get verifier information
(define-read-only (get-verifier (verifier-address principal))
  (map-get? verifiers { verifier: verifier-address })
)

;; Get verification session
(define-read-only (get-verification-session (session-id uint))
  (map-get? verification-sessions { session-id: session-id })
)

;; Get individual verification
(define-read-only (get-individual-verification (session-id uint) (verifier principal))
  (map-get? individual-verifications { session-id: session-id, verifier: verifier })
)

;; Get consensus data
(define-read-only (get-consensus-data (session-id uint))
  (map-get? consensus-tracking { session-id: session-id })
)

;; Get verification evidence
(define-read-only (get-evidence (session-id uint) (evidence-id uint))
  (map-get? verification-evidence { session-id: session-id, evidence-id: evidence-id })
)

;; Get dispute case
(define-read-only (get-dispute (dispute-id uint))
  (map-get? dispute-cases { dispute-id: dispute-id })
)

;; Get verifier rewards
(define-read-only (get-verifier-rewards (verifier-address principal))
  (map-get? verifier-rewards { verifier: verifier-address })
)

;; Get platform statistics
(define-read-only (get-platform-statistics)
  {
    total-verifiers: (var-get total-verifiers),
    total-sessions: (var-get total-verification-sessions),
    active-sessions: (get-stat u1),
    completed-sessions: (get-stat u2),
    consensus-threshold: (var-get consensus-threshold),
    base-stake: (var-get base-stake-amount),
    reward-pool: (var-get reward-pool)
  }
)

;; Check if verifier is eligible for verification level
(define-read-only (is-eligible-for-level (verifier-address principal) (verification-level uint))
  (let (
    (verifier-info (map-get? verifiers { verifier: verifier-address }))
  )
    (if (is-some verifier-info)
      (let (
        (info (unwrap-panic verifier-info))
      )
        (and
          (get active info)
          (get verified info)
          (meets-reputation-requirement (get verifier-type info) (get reputation-score info) verification-level)
        )
      )
      false
    )
  )
)

;; Admin Functions

;; Transfer admin privileges
(define-public (transfer-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

;; Update consensus threshold
(define-public (update-consensus-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (asserts! (and (>= new-threshold u51) (<= new-threshold u95)) ERR_INVALID_PARAMETER)
    (var-set consensus-threshold new-threshold)
    (ok true)
  )
)

;; Update base stake amount
(define-public (update-base-stake (new-amount uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (var-set base-stake-amount new-amount)
    (ok true)
  )
)