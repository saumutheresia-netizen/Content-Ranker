;; Content Curation Smart Contract
;; A decentralized platform for content curation with voting, reputation, and rewards

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u401))
(define-constant ERR-CONTENT-NOT-FOUND (err u404))
(define-constant ERR-ALREADY-VOTED (err u409))
(define-constant ERR-INSUFFICIENT-BALANCE (err u402))
(define-constant ERR-INVALID-AMOUNT (err u400))
(define-constant ERR-CONTENT-ALREADY-EXISTS (err u410))
(define-constant ERR-INVALID-CURATOR (err u403))
(define-constant ERR-VOTING-PERIOD-ENDED (err u411))
(define-constant ERR-CONTENT-NOT-ACTIVE (err u412))
(define-constant ERR-INVALID-INPUT (err u413))
(define-constant ERR-EMPTY-STRING (err u414))
(define-constant ERR-INVALID-CATEGORY (err u415))

;; Configuration constants
(define-constant VOTING-PERIOD u144) ;; ~1 day in blocks (assuming 10min blocks)
(define-constant MIN-CURATOR-REPUTATION u10)
(define-constant SUBMISSION-FEE u1000000) ;; 1 STX in microSTX
(define-constant CURATOR-REWARD-PERCENTAGE u20) ;; 20% of total rewards
(define-constant AUTHOR-REWARD-PERCENTAGE u60) ;; 60% of total rewards
(define-constant VOTER-REWARD-PERCENTAGE u20) ;; 20% of total rewards
(define-constant MAX-CATEGORY-WEIGHT u1000)
(define-constant MAX-REPUTATION u10000)

;; Data Variables
(define-data-var content-id-nonce uint u0)
(define-data-var total-rewards-pool uint u0)
(define-data-var platform-fee-percentage uint u5) ;; 5% platform fee

;; Content status enum
(define-constant STATUS-PENDING u0)
(define-constant STATUS-APPROVED u1)
(define-constant STATUS-REJECTED u2)
(define-constant STATUS-FLAGGED u3)

;; Maps for content storage
(define-map contents 
    uint 
    {
        author: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        content-hash: (string-ascii 64), ;; IPFS hash or similar
        category: (string-ascii 50),
        created-at: uint,
        voting-ends-at: uint,
        status: uint,
        upvotes: uint,
        downvotes: uint,
        total-rewards: uint,
        curator: (optional principal)
    }
)

;; Map for user reputation scores
(define-map user-reputation principal uint)

;; Map for user voting history (content-id -> principal -> vote-type)
(define-map votes {content-id: uint, voter: principal} {vote: bool, weight: uint, timestamp: uint})

;; Map for curator assignments
(define-map curator-assignments principal (list 50 uint))

;; Map for content categories and their weights
(define-map category-weights (string-ascii 50) uint)

;; Map for user balances (for internal token system)
(define-map user-balances principal uint)

;; Map for content tags
(define-map content-tags uint (list 10 (string-ascii 20)))

;; Map for user preferences
(define-map user-preferences principal {categories: (list 10 (string-ascii 50)), min-reputation: uint})

;; Approved categories list
(define-data-var approved-categories (list 20 (string-ascii 50)) 
    (list "technology" "science" "art" "entertainment" "news" "education" "health" "sports" "business" "politics"))

;; Initialize default category weights
(map-set category-weights "technology" u100)
(map-set category-weights "science" u100)
(map-set category-weights "art" u80)
(map-set category-weights "entertainment" u60)
(map-set category-weights "news" u90)
(map-set category-weights "education" u100)
(map-set category-weights "health" u95)
(map-set category-weights "sports" u70)
(map-set category-weights "business" u85)
(map-set category-weights "politics" u75)

;; Helper Functions

;; Validate string is not empty
(define-private (is-string-valid (str (string-ascii 500)))
    (> (len str) u0)
)

;; Validate title
(define-private (is-title-valid (title (string-ascii 100)))
    (and 
        (> (len title) u0)
        (<= (len title) u100)
    )
)

;; Validate description
(define-private (is-description-valid (description (string-ascii 500)))
    (and 
        (> (len description) u0)
        (<= (len description) u500)
    )
)

;; Validate content hash (basic IPFS hash format check)
(define-private (is-content-hash-valid (content-hash (string-ascii 64)))
    (and 
        (> (len content-hash) u40) ;; Minimum hash length
        (<= (len content-hash) u64)
    )
)

;; Validate category exists in approved list
(define-private (is-category-valid (category (string-ascii 50)))
    (is-some (index-of (var-get approved-categories) category))
)

;; Check if a tag is invalid
(define-private (is-tag-invalid (tag (string-ascii 20)))
    (or 
        (is-eq (len tag) u0)
        (> (len tag) u20)
    )
)

;; Validate tags list - simplified approach
(define-private (are-tags-valid (tags (list 10 (string-ascii 20))))
    (and 
        (<= (len tags) u10)
        (is-eq (len (filter is-tag-invalid tags)) u0)
    )
)

;; Validate amount is reasonable
(define-private (is-amount-valid (amount uint))
    (and 
        (> amount u0)
        (<= amount u1000000000000) ;; Reasonable upper limit
    )
)

;; Validate weight is within bounds
(define-private (is-weight-valid (weight uint))
    (<= weight MAX-CATEGORY-WEIGHT)
)

;; Validate reputation value
(define-private (is-reputation-valid (reputation uint))
    (<= reputation MAX-REPUTATION)
)

;; Validate content ID exists and is reasonable
(define-private (is-content-id-valid (content-id uint))
    (and 
        (> content-id u0)
        (<= content-id (var-get content-id-nonce))
        (is-some (map-get? contents content-id))
    )
)

;; Check if a category is invalid
(define-private (is-category-invalid (category (string-ascii 50)))
    (not (is-category-valid category))
)

;; Validate categories list - simplified approach
(define-private (are-categories-valid (categories (list 10 (string-ascii 50))))
    (and 
        (<= (len categories) u10)
        (is-eq (len (filter is-category-invalid categories)) u0)
    )
)

;; Get current block height
(define-private (get-current-block) 
    stacks-block-height
)

;; Calculate weighted vote based on user reputation
(define-private (calculate-vote-weight (voter principal))
    (let ((reputation (default-to u1 (map-get? user-reputation voter))))
        (if (>= reputation u100)
            u10
            (if (>= reputation u50)
                u5
                (if (>= reputation u20)
                    u3
                    u1
                )
            )
        )
    )
)

;; Get user reputation with default
(define-private (get-user-reputation (user principal))
    (default-to u0 (map-get? user-reputation user))
)

;; Update user reputation with bounds checking
(define-private (update-reputation (user principal) (change int))
    (let ((current-rep (get-user-reputation user)))
        (if (< change 0)
            (if (>= current-rep (to-uint (- change)))
                (map-set user-reputation user (- current-rep (to-uint (- change))))
                (map-set user-reputation user u0)
            )
            (let ((new-rep (+ current-rep (to-uint change))))
                (map-set user-reputation user (if (> new-rep MAX-REPUTATION) MAX-REPUTATION new-rep))
            )
        )
    )
)

;; Check if user is authorized curator
(define-private (is-authorized-curator (user principal))
    (>= (get-user-reputation user) MIN-CURATOR-REPUTATION)
)

;; Calculate content score based on votes and weights
(define-private (calculate-content-score (content-id uint))
    (match (map-get? contents content-id)
        content-data 
        (let ((category-weight (default-to u50 (map-get? category-weights (get category content-data))))
              (upvotes (get upvotes content-data))
              (downvotes (get downvotes content-data))
              (net-votes (if (> upvotes downvotes) (- upvotes downvotes) u0)))
            (* net-votes category-weight)
        )
        u0
    )
)

;; Add tokens to user balance
(define-private (add-to-balance (user principal) (amount uint))
    (let ((current-balance (default-to u0 (map-get? user-balances user))))
        (map-set user-balances user (+ current-balance amount))
        true
    )
)

;; Distribute rewards for approved content
(define-private (distribute-rewards (content-id uint))
    (match (map-get? contents content-id)
        content-data
        (let ((content-score (calculate-content-score content-id))
              (total-reward (* content-score u1000))) ;; Base reward calculation
            
            ;; Update content total rewards
            (map-set contents content-id (merge content-data {total-rewards: total-reward}))
            
            ;; Calculate individual reward portions
            (let ((author-reward (/ (* total-reward AUTHOR-REWARD-PERCENTAGE) u100))
                  (curator-reward (/ (* total-reward CURATOR-REWARD-PERCENTAGE) u100))
                  (voter-reward-pool (/ (* total-reward VOTER-REWARD-PERCENTAGE) u100)))
                
                ;; Distribute to author
                (add-to-balance (get author content-data) author-reward)
                
                ;; Distribute to curator if assigned
                (match (get curator content-data)
                    curator-principal (add-to-balance curator-principal curator-reward)
                    true ;; No curator assigned
                )
                
                ;; Update author reputation significantly for approved content
                (update-reputation (get author content-data) 10)
                
                ;; Update curator reputation if assigned
                (match (get curator content-data)
                    curator-principal (update-reputation curator-principal 5)
                    true
                )
                
                true
            )
        )
        false ;; Content not found
    )
)

;; Public Functions

;; Submit new content with validation
(define-public (submit-content 
    (title (string-ascii 100))
    (description (string-ascii 500))
    (content-hash (string-ascii 64))
    (category (string-ascii 50))
    (tags (list 10 (string-ascii 20))))
    (begin
        ;; Validate all inputs
        (asserts! (is-title-valid title) ERR-EMPTY-STRING)
        (asserts! (is-description-valid description) ERR-EMPTY-STRING)
        (asserts! (is-content-hash-valid content-hash) ERR-INVALID-INPUT)
        (asserts! (is-category-valid category) ERR-INVALID-CATEGORY)
        (asserts! (are-tags-valid tags) ERR-INVALID-INPUT)
        
        (let ((content-id (+ (var-get content-id-nonce) u1))
              (current-block (get-current-block)))
            ;; Transfer submission fee
            (try! (stx-transfer? SUBMISSION-FEE tx-sender (as-contract tx-sender)))
            
            ;; Create content entry with validated inputs
            (map-set contents content-id {
                author: tx-sender,
                title: title,
                description: description,
                content-hash: content-hash,
                category: category,
                created-at: current-block,
                voting-ends-at: (+ current-block VOTING-PERIOD),
                status: STATUS-PENDING,
                upvotes: u0,
                downvotes: u0,
                total-rewards: u0,
                curator: none
            })
            
            ;; Store validated tags
            (map-set content-tags content-id tags)
            
            ;; Update content ID nonce
            (var-set content-id-nonce content-id)
            
            ;; Add submission fee to rewards pool
            (var-set total-rewards-pool (+ (var-get total-rewards-pool) SUBMISSION-FEE))
            
            ;; Give author initial reputation boost
            (update-reputation tx-sender 1)
            
            (ok content-id)
        )
    )
)

;; Assign curator to content with validation
(define-public (assign-curator (content-id uint) (curator principal))
    (begin
        ;; Validate content-id
        (asserts! (is-content-id-valid content-id) ERR-CONTENT-NOT-FOUND)
        
        (let ((content-data (unwrap! (map-get? contents content-id) ERR-CONTENT-NOT-FOUND))
              (current-assignments (default-to (list) (map-get? curator-assignments curator))))
            ;; Check authorization
            (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-authorized-curator tx-sender)) ERR-NOT-AUTHORIZED)
            (asserts! (is-authorized-curator curator) ERR-INVALID-CURATOR)
            (asserts! (is-eq (get status content-data) STATUS-PENDING) ERR-CONTENT-NOT-ACTIVE)
            
            ;; Update content with curator
            (map-set contents content-id (merge content-data {curator: (some curator)}))
            
            ;; Update curator assignments
            (map-set curator-assignments curator (unwrap-panic (as-max-len? (append current-assignments content-id) u50)))
            
            (ok true)
        )
    )
)

;; Vote on content (true = upvote, false = downvote)
(define-public (vote-on-content (content-id uint) (vote bool))
    (begin
        ;; Validate content-id
        (asserts! (is-content-id-valid content-id) ERR-CONTENT-NOT-FOUND)
        
        (let ((content-data (unwrap! (map-get? contents content-id) ERR-CONTENT-NOT-FOUND))
              (voter-weight (calculate-vote-weight tx-sender))
              (current-block (get-current-block)))
            
            ;; Validate voting conditions
            (asserts! (is-eq (get status content-data) STATUS-PENDING) ERR-CONTENT-NOT-ACTIVE)
            (asserts! (< current-block (get voting-ends-at content-data)) ERR-VOTING-PERIOD-ENDED)
            (asserts! (is-none (map-get? votes {content-id: content-id, voter: tx-sender})) ERR-ALREADY-VOTED)
            
            ;; Record vote
            (map-set votes {content-id: content-id, voter: tx-sender} {
                vote: vote,
                weight: voter-weight,
                timestamp: current-block
            })
            
            ;; Update vote counts
            (if vote
                (map-set contents content-id (merge content-data {upvotes: (+ (get upvotes content-data) voter-weight)}))
                (map-set contents content-id (merge content-data {downvotes: (+ (get downvotes content-data) voter-weight)}))
            )
            
            ;; Give voter reputation boost for participation
            (update-reputation tx-sender 1)
            
            (ok true)
        )
    )
)

;; Finalize content curation (can be called after voting period ends)
(define-public (finalize-content (content-id uint))
    (begin
        ;; Validate content-id
        (asserts! (is-content-id-valid content-id) ERR-CONTENT-NOT-FOUND)
        
        (let ((content-data (unwrap! (map-get? contents content-id) ERR-CONTENT-NOT-FOUND))
              (current-block (get-current-block)))
            
            ;; Check if voting period has ended
            (asserts! (>= current-block (get voting-ends-at content-data)) ERR-VOTING-PERIOD-ENDED)
            (asserts! (is-eq (get status content-data) STATUS-PENDING) ERR-CONTENT-NOT-ACTIVE)
            
            (let ((upvotes (get upvotes content-data))
                  (downvotes (get downvotes content-data))
                  (new-status (if (> upvotes downvotes) STATUS-APPROVED STATUS-REJECTED)))
                
                ;; Update content status
                (map-set contents content-id (merge content-data {status: new-status}))
                
                ;; Distribute rewards if approved
                (if (is-eq new-status STATUS-APPROVED)
                    (distribute-rewards content-id)
                    true
                )
                
                (ok true)
            )
        )
    )
)

;; Flag inappropriate content with validation
(define-public (flag-content (content-id uint) (reason (string-ascii 200)))
    (begin
        ;; Validate inputs
        (asserts! (is-content-id-valid content-id) ERR-CONTENT-NOT-FOUND)
        (asserts! (is-string-valid reason) ERR-EMPTY-STRING)
        
        (let ((content-data (unwrap! (map-get? contents content-id) ERR-CONTENT-NOT-FOUND)))
            ;; Only authorized curators or contract owner can flag
            (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-authorized-curator tx-sender)) ERR-NOT-AUTHORIZED)
            
            ;; Update content status to flagged
            (map-set contents content-id (merge content-data {status: STATUS-FLAGGED}))
            
            ;; Penalize author reputation
            (update-reputation (get author content-data) -5)
            
            (ok true)
        )
    )
)

;; Set user preferences with validation
(define-public (set-user-preferences 
    (categories (list 10 (string-ascii 50)))
    (min-reputation uint))
    (begin
        ;; Validate inputs
        (asserts! (are-categories-valid categories) ERR-INVALID-CATEGORY)
        (asserts! (is-reputation-valid min-reputation) ERR-INVALID-AMOUNT)
        
        (map-set user-preferences tx-sender {
            categories: categories,
            min-reputation: min-reputation
        })
        (ok true)
    )
)

;; Withdraw user balance with validation
(define-public (withdraw-balance (amount uint))
    (begin
        ;; Validate amount
        (asserts! (is-amount-valid amount) ERR-INVALID-AMOUNT)
        
        (let ((user-balance (default-to u0 (map-get? user-balances tx-sender))))
            (asserts! (>= user-balance amount) ERR-INSUFFICIENT-BALANCE)
            
            ;; Update user balance
            (map-set user-balances tx-sender (- user-balance amount))
            
            ;; Transfer STX to user
            (as-contract (stx-transfer? amount tx-sender tx-sender))
        )
    )
)

;; Admin function to update category weights with validation
(define-public (update-category-weight (category (string-ascii 50)) (weight uint))
    (begin
        ;; Validate inputs
        (asserts! (is-category-valid category) ERR-INVALID-CATEGORY)
        (asserts! (is-weight-valid weight) ERR-INVALID-AMOUNT)
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        
        (map-set category-weights category weight)
        (ok true)
    )
)

;; Admin function to update platform fee with validation
(define-public (update-platform-fee (new-fee-percentage uint))
    (begin
        ;; Validate fee percentage
        (asserts! (<= new-fee-percentage u50) ERR-INVALID-AMOUNT) ;; Max 50% fee
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        
        (var-set platform-fee-percentage new-fee-percentage)
        (ok true)
    )
)

;; Admin function to add approved category
(define-public (add-approved-category (category (string-ascii 50)))
    (begin
        ;; Validate input
        (asserts! (> (len category) u0) ERR-EMPTY-STRING)
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        
        (let ((current-categories (var-get approved-categories)))
            (asserts! (is-none (index-of current-categories category)) ERR-CONTENT-ALREADY-EXISTS)
            (var-set approved-categories (unwrap-panic (as-max-len? (append current-categories category) u20)))
            (map-set category-weights category u50) ;; Default weight
            (ok true)
        )
    )
)

;; Read-only functions

;; Get content details
(define-read-only (get-content (content-id uint))
    (map-get? contents content-id)
)

;; Get user reputation
(define-read-only (get-reputation (user principal))
    (get-user-reputation user)
)

;; Get user balance
(define-read-only (get-balance (user principal))
    (default-to u0 (map-get? user-balances user))
)

;; Get vote information
(define-read-only (get-vote (content-id uint) (voter principal))
    (map-get? votes {content-id: content-id, voter: voter})
)

;; Get content tags
(define-read-only (get-content-tags (content-id uint))
    (default-to (list) (map-get? content-tags content-id))
)

;; Get category weight
(define-read-only (get-category-weight (category (string-ascii 50)))
    (default-to u50 (map-get? category-weights category))
)

;; Get user preferences
(define-read-only (get-user-preferences (user principal))
    (map-get? user-preferences user)
)

;; Get curator assignments
(define-read-only (get-curator-assignments (curator principal))
    (default-to (list) (map-get? curator-assignments curator))
)

;; Get content score
(define-read-only (get-content-score (content-id uint))
    (calculate-content-score content-id)
)

;; Get current content ID nonce
(define-read-only (get-current-content-id)
    (var-get content-id-nonce)
)

;; Get total rewards pool
(define-read-only (get-rewards-pool)
    (var-get total-rewards-pool)
)

;; Get approved categories
(define-read-only (get-approved-categories)
    (var-get approved-categories)
)

;; Check if user can vote (has sufficient reputation and hasn't voted)
(define-read-only (can-user-vote (content-id uint) (user principal))
    (let ((content-data (map-get? contents content-id))
          (user-rep (get-user-reputation user))
          (current-block (get-current-block)))
        (match content-data
            content-info
            (and 
                (>= user-rep u1) ;; Minimum reputation to vote
                (is-eq (get status content-info) STATUS-PENDING)
                (< current-block (get voting-ends-at content-info))
                (is-none (map-get? votes {content-id: content-id, voter: user}))
            )
            false
        )
    )
)

;; Get content by status
(define-read-only (is-content-status (content-id uint) (status uint))
    (match (map-get? contents content-id)
        content-data (is-eq (get status content-data) status)
        false
    )
)