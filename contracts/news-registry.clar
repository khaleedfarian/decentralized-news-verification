;; News Registry Contract
;; Core news article management and verification tracking system

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_PARAMETER (err u103))
(define-constant ERR_INSUFFICIENT_STAKE (err u104))
(define-constant ERR_INVALID_STATUS (err u105))
(define-constant ERR_CONTENT_TOO_LARGE (err u106))

;; Verification Status Constants
(define-constant STATUS_PENDING u0)
(define-constant STATUS_IN_REVIEW u1)
(define-constant STATUS_VERIFIED u2)
(define-constant STATUS_DISPUTED u3)
(define-constant STATUS_DEBUNKED u4)
(define-constant STATUS_WITHDRAWN u5)

;; Category Constants
(define-constant CATEGORY_POLITICS u0)
(define-constant CATEGORY_TECHNOLOGY u1)
(define-constant CATEGORY_HEALTH u2)
(define-constant CATEGORY_ENVIRONMENT u3)
(define-constant CATEGORY_ECONOMY u4)
(define-constant CATEGORY_SCIENCE u5)
(define-constant CATEGORY_SPORTS u6)
(define-constant CATEGORY_ENTERTAINMENT u7)
(define-constant CATEGORY_OTHER u8)

;; Priority Levels
(define-constant PRIORITY_LOW u0)
(define-constant PRIORITY_MEDIUM u1)
(define-constant PRIORITY_HIGH u2)
(define-constant PRIORITY_CRITICAL u3)

;; Data Variables
(define-data-var total-articles uint u0)
(define-data-var total-sources uint u0)
(define-data-var contract-admin principal CONTRACT_OWNER)
(define-data-var minimum-stake uint u1000000) ;; 1 STX in microSTX
(define-data-var verification-fee uint u100000) ;; 0.1 STX verification fee

;; Data Maps

;; News Articles Storage
(define-map news-articles
  { article-id: uint }
  {
    title: (string-ascii 200),
    content-hash: (buff 32),
    author: (string-ascii 100),
    source-id: uint,
    category: uint,
    priority: uint,
    tags: (list 10 (string-ascii 30)),
    submitted-by: principal,
    timestamp: uint,
    verification-status: uint,
    confidence-score: uint, ;; 0-100
    verification-count: uint,
    dispute-count: uint,
    last-updated: uint,
    stake-amount: uint,
    metadata: (string-ascii 500)
  }
)

;; News Sources Registry
(define-map news-sources
  { source-id: uint }
  {
    name: (string-ascii 100),
    domain: (string-ascii 100),
    credibility-score: uint, ;; 0-100
    verified: bool,
    registered-by: principal,
    registration-date: uint,
    article-count: uint,
    accuracy-rate: uint, ;; 0-100
    last-activity: uint,
    status: uint ;; 0=active, 1=suspended, 2=banned
  }
)

;; Article Verification History
(define-map verification-history
  { article-id: uint, verification-id: uint }
  {
    verifier: principal,
    status: uint,
    confidence: uint,
    timestamp: uint,
    notes: (string-ascii 300),
    evidence-hash: (optional (buff 32)),
    stake-amount: uint
  }
)

;; User Article Stakes
(define-map user-stakes
  { user: principal, article-id: uint }
  {
    amount: uint,
    position: uint, ;; 0=neutral, 1=support verification, 2=dispute
    timestamp: uint,
    locked: bool
  }
)

;; Article Categories Mapping
(define-map article-categories
  { category-id: uint }
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    article-count: uint,
    verification-threshold: uint,
    active: bool
  }
)

;; Content Hashes (prevent duplicates)
(define-map content-hashes
  { content-hash: (buff 32) }
  {
    article-id: uint,
    submitted-at: uint
  }
)

;; User Submission History
(define-map user-submissions
  { user: principal }
  {
    total-submitted: uint,
    verified-articles: uint,
    disputed-articles: uint,
    accuracy-rate: uint,
    total-stake: uint,
    registration-date: uint,
    reputation-score: uint
  }
)

;; Initialize default categories
(map-set article-categories { category-id: CATEGORY_POLITICS }
  { name: "Politics", description: "Political news and governance", article-count: u0, verification-threshold: u3, active: true })
(map-set article-categories { category-id: CATEGORY_TECHNOLOGY }
  { name: "Technology", description: "Tech industry and innovation", article-count: u0, verification-threshold: u2, active: true })
(map-set article-categories { category-id: CATEGORY_HEALTH }
  { name: "Health", description: "Medical and health-related news", article-count: u0, verification-threshold: u4, active: true })
(map-set article-categories { category-id: CATEGORY_ENVIRONMENT }
  { name: "Environment", description: "Environmental and climate news", article-count: u0, verification-threshold: u3, active: true })
(map-set article-categories { category-id: CATEGORY_ECONOMY }
  { name: "Economy", description: "Economic and financial news", article-count: u0, verification-threshold: u3, active: true })
(map-set article-categories { category-id: CATEGORY_SCIENCE }
  { name: "Science", description: "Scientific research and discoveries", article-count: u0, verification-threshold: u4, active: true })
(map-set article-categories { category-id: CATEGORY_SPORTS }
  { name: "Sports", description: "Sports news and events", article-count: u0, verification-threshold: u1, active: true })
(map-set article-categories { category-id: CATEGORY_ENTERTAINMENT }
  { name: "Entertainment", description: "Entertainment industry news", article-count: u0, verification-threshold: u1, active: true })
(map-set article-categories { category-id: CATEGORY_OTHER }
  { name: "Other", description: "Miscellaneous news", article-count: u0, verification-threshold: u2, active: true })

;; Public Functions

;; Submit a news article for verification
(define-public (submit-article
  (title (string-ascii 200))
  (content-hash (buff 32))
  (author (string-ascii 100))
  (source-id uint)
  (category uint)
  (priority uint)
  (tags (list 10 (string-ascii 30)))
  (metadata (string-ascii 500))
  (stake-amount uint)
)
  (let (
    (article-id (+ (var-get total-articles) u1))
    (sender tx-sender)
  )
    ;; Validation checks
    (asserts! (>= stake-amount (var-get minimum-stake)) ERR_INSUFFICIENT_STAKE)
    (asserts! (<= category CATEGORY_OTHER) ERR_INVALID_PARAMETER)
    (asserts! (<= priority PRIORITY_CRITICAL) ERR_INVALID_PARAMETER)
    (asserts! (> (len title) u0) ERR_INVALID_PARAMETER)
    (asserts! (> (len author) u0) ERR_INVALID_PARAMETER)
    (asserts! (is-none (map-get? content-hashes { content-hash: content-hash })) ERR_ALREADY_EXISTS)
    
    ;; Check if source exists
    (asserts! (is-some (map-get? news-sources { source-id: source-id })) ERR_NOT_FOUND)
    
    ;; Create the article
    (map-set news-articles
      { article-id: article-id }
      {
        title: title,
        content-hash: content-hash,
        author: author,
        source-id: source-id,
        category: category,
        priority: priority,
        tags: tags,
        submitted-by: sender,
        timestamp: block-height,
        verification-status: STATUS_PENDING,
        confidence-score: u0,
        verification-count: u0,
        dispute-count: u0,
        last-updated: block-height,
        stake-amount: stake-amount,
        metadata: metadata
      }
    )
    
    ;; Record content hash to prevent duplicates
    (map-set content-hashes
      { content-hash: content-hash }
      { article-id: article-id, submitted-at: block-height }
    )
    
    ;; Record user stake
    (map-set user-stakes
      { user: sender, article-id: article-id }
      { amount: stake-amount, position: u1, timestamp: block-height, locked: true }
    )
    
    ;; Update user submission history
    (let (
      (user-stats (default-to 
        { total-submitted: u0, verified-articles: u0, disputed-articles: u0, 
          accuracy-rate: u0, total-stake: u0, registration-date: block-height, reputation-score: u50 }
        (map-get? user-submissions { user: sender })
      ))
    )
      (map-set user-submissions
        { user: sender }
        (merge user-stats {
          total-submitted: (+ (get total-submitted user-stats) u1),
          total-stake: (+ (get total-stake user-stats) stake-amount)
        })
      )
    )
    
    ;; Update category article count
    (let (
      (category-data (unwrap! (map-get? article-categories { category-id: category }) ERR_NOT_FOUND))
    )
      (map-set article-categories
        { category-id: category }
        (merge category-data { article-count: (+ (get article-count category-data) u1) })
      )
    )
    
    ;; Update source article count
    (let (
      (source-data (unwrap! (map-get? news-sources { source-id: source-id }) ERR_NOT_FOUND))
    )
      (map-set news-sources
        { source-id: source-id }
        (merge source-data { 
          article-count: (+ (get article-count source-data) u1),
          last-activity: block-height
        })
      )
    )
    
    ;; Update totals
    (var-set total-articles article-id)
    
    (ok article-id)
  )
)

;; Register a news source
(define-public (register-source 
  (name (string-ascii 100))
  (domain (string-ascii 100))
)
  (let (
    (source-id (+ (var-get total-sources) u1))
    (sender tx-sender)
  )
    ;; Validation
    (asserts! (> (len name) u0) ERR_INVALID_PARAMETER)
    (asserts! (> (len domain) u0) ERR_INVALID_PARAMETER)
    
    ;; Create source
    (map-set news-sources
      { source-id: source-id }
      {
        name: name,
        domain: domain,
        credibility-score: u50, ;; Start with neutral score
        verified: false,
        registered-by: sender,
        registration-date: block-height,
        article-count: u0,
        accuracy-rate: u0,
        last-activity: block-height,
        status: u0
      }
    )
    
    ;; Update total
    (var-set total-sources source-id)
    
    (ok source-id)
  )
)

;; Update article verification status (admin only)
(define-public (update-verification-status
  (article-id uint)
  (new-status uint)
  (confidence-score uint)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (asserts! (<= new-status STATUS_WITHDRAWN) ERR_INVALID_STATUS)
    (asserts! (<= confidence-score u100) ERR_INVALID_PARAMETER)
    
    (let (
      (article (unwrap! (map-get? news-articles { article-id: article-id }) ERR_NOT_FOUND))
    )
      (map-set news-articles
        { article-id: article-id }
        (merge article {
          verification-status: new-status,
          confidence-score: confidence-score,
          last-updated: block-height
        })
      )
      
      ;; Update user stats based on verification result
      (let (
        (submitter (get submitted-by article))
        (user-stats (unwrap! (map-get? user-submissions { user: submitter }) ERR_NOT_FOUND))
      )
        (if (is-eq new-status STATUS_VERIFIED)
          (map-set user-submissions
            { user: submitter }
            (merge user-stats {
              verified-articles: (+ (get verified-articles user-stats) u1)
            })
          )
          (if (is-eq new-status STATUS_DEBUNKED)
            (map-set user-submissions
              { user: submitter }
              (merge user-stats {
                disputed-articles: (+ (get disputed-articles user-stats) u1)
              })
            )
            true
          )
        )
      )
      
      (ok true)
    )
  )
)

;; Verify news source (admin only)
(define-public (verify-source (source-id uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    
    (let (
      (source (unwrap! (map-get? news-sources { source-id: source-id }) ERR_NOT_FOUND))
    )
      (map-set news-sources
        { source-id: source-id }
        (merge source { verified: true })
      )
      
      (ok true)
    )
  )
)

;; Update source credibility score (admin only)
(define-public (update-source-credibility
  (source-id uint)
  (new-score uint)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (asserts! (<= new-score u100) ERR_INVALID_PARAMETER)
    
    (let (
      (source (unwrap! (map-get? news-sources { source-id: source-id }) ERR_NOT_FOUND))
    )
      (map-set news-sources
        { source-id: source-id }
        (merge source { credibility-score: new-score })
      )
      
      (ok true)
    )
  )
)

;; Withdraw article (submitter only)
(define-public (withdraw-article (article-id uint))
  (let (
    (article (unwrap! (map-get? news-articles { article-id: article-id }) ERR_NOT_FOUND))
    (sender tx-sender)
  )
    (asserts! (is-eq sender (get submitted-by article)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get verification-status article) STATUS_PENDING) ERR_INVALID_STATUS)
    
    ;; Update article status
    (map-set news-articles
      { article-id: article-id }
      (merge article {
        verification-status: STATUS_WITHDRAWN,
        last-updated: block-height
      })
    )
    
    ;; Unlock user stake
    (let (
      (stake-info (map-get? user-stakes { user: sender, article-id: article-id }))
    )
      (if (is-some stake-info)
        (map-set user-stakes
          { user: sender, article-id: article-id }
          (merge (unwrap-panic stake-info) { locked: false })
        )
        true
      )
    )
    
    (ok true)
  )
)

;; Record verification attempt
(define-public (record-verification
  (article-id uint)
  (verification-id uint)
  (status uint)
  (confidence uint)
  (notes (string-ascii 300))
  (evidence-hash (optional (buff 32)))
  (stake-amount uint)
)
  (let (
    (article (unwrap! (map-get? news-articles { article-id: article-id }) ERR_NOT_FOUND))
    (sender tx-sender)
  )
    (asserts! (<= confidence u100) ERR_INVALID_PARAMETER)
    (asserts! (<= status STATUS_WITHDRAWN) ERR_INVALID_STATUS)
    
    ;; Record the verification
    (map-set verification-history
      { article-id: article-id, verification-id: verification-id }
      {
        verifier: sender,
        status: status,
        confidence: confidence,
        timestamp: block-height,
        notes: notes,
        evidence-hash: evidence-hash,
        stake-amount: stake-amount
      }
    )
    
    ;; Update article verification count
    (map-set news-articles
      { article-id: article-id }
      (merge article {
        verification-count: (+ (get verification-count article) u1),
        last-updated: block-height
      })
    )
    
    (ok true)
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

;; Update minimum stake requirement
(define-public (update-minimum-stake (new-minimum uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    (var-set minimum-stake new-minimum)
    (ok true)
  )
)

;; Suspend news source (admin only)
(define-public (suspend-source (source-id uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_UNAUTHORIZED)
    
    (let (
      (source (unwrap! (map-get? news-sources { source-id: source-id }) ERR_NOT_FOUND))
    )
      (map-set news-sources
        { source-id: source-id }
        (merge source { status: u1 }) ;; Suspended
      )
      
      (ok true)
    )
  )
)

;; Read-Only Functions

;; Get article details
(define-read-only (get-article (article-id uint))
  (map-get? news-articles { article-id: article-id })
)

;; Get source details
(define-read-only (get-source (source-id uint))
  (map-get? news-sources { source-id: source-id })
)

;; Get user submission stats
(define-read-only (get-user-stats (user principal))
  (map-get? user-submissions { user: user })
)

;; Get category information
(define-read-only (get-category (category-id uint))
  (map-get? article-categories { category-id: category-id })
)

;; Get verification history
(define-read-only (get-verification (article-id uint) (verification-id uint))
  (map-get? verification-history { article-id: article-id, verification-id: verification-id })
)

;; Get user stake information
(define-read-only (get-user-stake (user principal) (article-id uint))
  (map-get? user-stakes { user: user, article-id: article-id })
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-articles: (var-get total-articles),
    total-sources: (var-get total-sources),
    minimum-stake: (var-get minimum-stake),
    verification-fee: (var-get verification-fee),
    contract-admin: (var-get contract-admin)
  }
)

;; Check if content hash exists
(define-read-only (content-exists (content-hash (buff 32)))
  (is-some (map-get? content-hashes { content-hash: content-hash }))
)

;; Get article by content hash
(define-read-only (get-article-by-hash (content-hash (buff 32)))
  (map-get? content-hashes { content-hash: content-hash })
)

;; Calculate user accuracy rate
(define-read-only (calculate-accuracy-rate (user principal))
  (let (
    (user-stats (map-get? user-submissions { user: user }))
  )
    (if (is-some user-stats)
      (let (
        (stats (unwrap-panic user-stats))
        (total (get total-submitted stats))
        (verified (get verified-articles stats))
      )
        (if (> total u0)
          (/ (* verified u100) total)
          u0
        )
      )
      u0
    )
  )
)