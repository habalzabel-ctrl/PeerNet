;; Review System Contract for PeerNet
;; Manages peer review process, reviewer credentials, and reputation system

;; ===============================
;; Constants and Error Codes
;; ===============================

(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_REVIEWER_NOT_FOUND (err u201))
(define-constant ERR_REVIEW_NOT_FOUND (err u202))
(define-constant ERR_REVIEW_ALREADY_EXISTS (err u203))
(define-constant ERR_INVALID_SCORE (err u204))
(define-constant ERR_REVIEW_DEADLINE_PASSED (err u205))
(define-constant ERR_CONFLICT_OF_INTEREST (err u206))
(define-constant ERR_INSUFFICIENT_REPUTATION (err u207))
(define-constant ERR_ALREADY_REVIEWER (err u208))
(define-constant ERR_INVALID_ASSIGNMENT (err u209))

(define-constant MAX_REVIEW_COMMENT_LENGTH u2000)
(define-constant MIN_REVIEWER_REPUTATION u50)
(define-constant REVIEW_DEADLINE_BLOCKS u4320) ;; ~30 days at 10 min blocks
(define-constant REPUTATION_BONUS_QUALITY u10)
(define-constant REPUTATION_BONUS_TIMELINESS u5)
(define-constant MIN_SCORE u1)
(define-constant MAX_SCORE u10)

;; Contract owner
(define-constant CONTRACT_OWNER tx-sender)

;; Review status constants
(define-constant REVIEW_STATUS_ASSIGNED u1)
(define-constant REVIEW_STATUS_IN_PROGRESS u2)
(define-constant REVIEW_STATUS_SUBMITTED u3)
(define-constant REVIEW_STATUS_APPROVED u4)
(define-constant REVIEW_STATUS_DISPUTED u5)

;; Review criteria constants
(define-constant CRITERIA_NOVELTY u1)
(define-constant CRITERIA_METHODOLOGY u2)
(define-constant CRITERIA_CLARITY u3)
(define-constant CRITERIA_TECHNICAL_QUALITY u4)
(define-constant CRITERIA_REPRODUCIBILITY u5)
(define-constant CRITERIA_ETHICS u6)

;; ===============================
;; Data Structures
;; ===============================

;; Reviewer profiles
(define-map reviewers
  principal
  {
    name: (string-ascii 100),
    institution: (string-ascii 100),
    expertise-areas: (list 5 (string-ascii 50)),
    reputation-score: uint,
    total-reviews: uint,
    completed-reviews: uint,
    average-review-quality: uint,
    timeliness-score: uint,
    verified: bool,
    registration-date: uint,
    last-review-date: uint
  }
)

;; Review assignments
(define-map review-assignments
  { paper-id: uint, reviewer: principal }
  {
    assignment-date: uint,
    deadline: uint,
    status: uint,
    assigned-by: principal,
    priority: uint,
    compensation: uint
  }
)

;; Review submissions
(define-map reviews
  { paper-id: uint, reviewer: principal }
  {
    submission-date: uint,
    overall-score: uint,
    novelty-score: uint,
    methodology-score: uint,
    clarity-score: uint,
    technical-score: uint,
    reproducibility-score: uint,
    ethics-score: uint,
    comments: (string-ascii 2000),
    recommendation: uint, ;; 1=reject, 2=major revision, 3=minor revision, 4=accept
    confidence-level: uint, ;; 1-5 scale
    review-quality-score: uint, ;; Calculated post-submission
    is-anonymous: bool
  }
)

;; Review counter for tracking
(define-data-var review-counter uint u0)

;; Reviewer expertise mapping
(define-map expertise-reviewers
  (string-ascii 50) ;; expertise area
  (list 20 principal) ;; reviewers with this expertise
)

;; Paper review summary
(define-map paper-review-summary
  uint ;; paper-id
  {
    total-reviewers: uint,
    completed-reviews: uint,
    average-score: uint,
    consensus-recommendation: uint,
    review-quality-average: uint,
    last-review-date: uint
  }
)

;; Conflict of interest records
(define-map conflict-records
  { paper-id: uint, reviewer: principal }
  {
    conflict-type: uint, ;; 1=institutional, 2=collaboration, 3=financial, 4=personal
    reported-by: principal,
    report-date: uint,
    verified: bool
  }
)

;; Review quality feedback
(define-map review-feedback
  { paper-id: uint, reviewer: principal, feedback-by: principal }
  {
    quality-rating: uint, ;; 1-10 scale
    usefulness-rating: uint,
    thoroughness-rating: uint,
    feedback-date: uint,
    comments: (string-ascii 500)
  }
)

;; ===============================
;; Reviewer Management Functions
;; ===============================

;; Register as reviewer
(define-public (register-reviewer
    (name (string-ascii 100))
    (institution (string-ascii 100))
    (expertise-areas (list 5 (string-ascii 50)))
  )
  (let (
    (reviewer tx-sender)
  )
    (asserts! (is-none (map-get? reviewers reviewer)) ERR_ALREADY_REVIEWER)
    (asserts! (> (len name) u0) ERR_INVALID_ASSIGNMENT)
    (asserts! (> (len institution) u0) ERR_INVALID_ASSIGNMENT)
    (asserts! (> (len expertise-areas) u0) ERR_INVALID_ASSIGNMENT)
    
    (map-set reviewers reviewer {
      name: name,
      institution: institution,
      expertise-areas: expertise-areas,
      reputation-score: u100, ;; Starting reputation
      total-reviews: u0,
      completed-reviews: u0,
      average-review-quality: u0,
      timeliness-score: u100,
      verified: false,
      registration-date: burn-block-height,
      last-review-date: u0
    })
    
    ;; Add reviewer to expertise areas
    (unwrap! (add-reviewer-to-expertise-areas reviewer expertise-areas) (err u500))
    
    (ok true)
  )
)

;; Update reviewer profile
(define-public (update-reviewer-profile
    (name (string-ascii 100))
    (institution (string-ascii 100))
    (expertise-areas (list 5 (string-ascii 50)))
  )
  (let (
    (reviewer tx-sender)
    (profile (unwrap! (map-get? reviewers reviewer) ERR_REVIEWER_NOT_FOUND))
  )
    (map-set reviewers reviewer
      (merge profile {
        name: name,
        institution: institution,
        expertise-areas: expertise-areas
      })
    )
    
    (ok true)
  )
)

;; Add reviewer to expertise areas (helper function)
(define-private (add-reviewer-to-expertise-areas 
    (reviewer principal) 
    (areas (list 5 (string-ascii 50)))
  )
  (begin
    ;; In a full implementation, this would iterate through areas
    ;; and add the reviewer to each expertise mapping
    (ok true)
  )
)

;; Verify reviewer (admin only)
(define-public (verify-reviewer (reviewer principal))
  (let (
    (profile (unwrap! (map-get? reviewers reviewer) ERR_REVIEWER_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set reviewers reviewer
      (merge profile { verified: true })
    )
    
    (ok true)
  )
)

;; ===============================
;; Review Assignment Functions
;; ===============================

;; Assign reviewer to paper (admin or editor)
(define-public (assign-reviewer
    (paper-id uint)
    (reviewer principal)
    (priority uint)
    (compensation uint)
  )
  (let (
    (reviewer-profile (unwrap! (map-get? reviewers reviewer) ERR_REVIEWER_NOT_FOUND))
    (assignment-key { paper-id: paper-id, reviewer: reviewer })
    (current-block burn-block-height)
    (deadline (+ current-block REVIEW_DEADLINE_BLOCKS))
  )
    ;; Check authorization (simplified - in practice would check editor status)
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    ;; Check if reviewer is verified and has sufficient reputation
    (asserts! (get verified reviewer-profile) ERR_UNAUTHORIZED)
    (asserts! (>= (get reputation-score reviewer-profile) MIN_REVIEWER_REPUTATION) ERR_INSUFFICIENT_REPUTATION)
    
    ;; Check for conflicts of interest
    (asserts! (is-none (map-get? conflict-records assignment-key)) ERR_CONFLICT_OF_INTEREST)
    
    ;; Check if assignment already exists
    (asserts! (is-none (map-get? review-assignments assignment-key)) ERR_REVIEW_ALREADY_EXISTS)
    
    ;; Create assignment
    (map-set review-assignments assignment-key {
      assignment-date: current-block,
      deadline: deadline,
      status: REVIEW_STATUS_ASSIGNED,
      assigned-by: tx-sender,
      priority: priority,
      compensation: compensation
    })
    
    ;; Update reviewer stats
    (map-set reviewers reviewer
      (merge reviewer-profile {
        total-reviews: (+ (get total-reviews reviewer-profile) u1)
      })
    )
    
    (ok true)
  )
)

;; Accept review assignment
(define-public (accept-review-assignment (paper-id uint))
  (let (
    (reviewer tx-sender)
    (assignment-key { paper-id: paper-id, reviewer: reviewer })
    (assignment (unwrap! (map-get? review-assignments assignment-key) ERR_INVALID_ASSIGNMENT))
  )
    ;; Check if assignment exists and is still valid
    (asserts! (is-eq (get status assignment) REVIEW_STATUS_ASSIGNED) ERR_INVALID_ASSIGNMENT)
    (asserts! (<= burn-block-height (get deadline assignment)) ERR_REVIEW_DEADLINE_PASSED)
    
    ;; Update assignment status
    (map-set review-assignments assignment-key
      (merge assignment {
        status: REVIEW_STATUS_IN_PROGRESS
      })
    )
    
    (ok true)
  )
)

;; Decline review assignment
(define-public (decline-review-assignment (paper-id uint))
  (let (
    (reviewer tx-sender)
    (assignment-key { paper-id: paper-id, reviewer: reviewer })
  )
    (asserts! (is-some (map-get? review-assignments assignment-key)) ERR_INVALID_ASSIGNMENT)
    
    ;; Remove assignment
    (map-delete review-assignments assignment-key)
    
    (ok true)
  )
)

;; ===============================
;; Review Submission Functions
;; ===============================

;; Submit review
(define-public (submit-review
    (paper-id uint)
    (overall-score uint)
    (novelty-score uint)
    (methodology-score uint)
    (clarity-score uint)
    (technical-score uint)
    (reproducibility-score uint)
    (ethics-score uint)
    (comments (string-ascii 2000))
    (recommendation uint)
    (confidence-level uint)
    (is-anonymous bool)
  )
  (let (
    (reviewer tx-sender)
    (review-key { paper-id: paper-id, reviewer: reviewer })
    (assignment (unwrap! (map-get? review-assignments review-key) ERR_INVALID_ASSIGNMENT))
    (reviewer-profile (unwrap! (map-get? reviewers reviewer) ERR_REVIEWER_NOT_FOUND))
    (current-block burn-block-height)
  )
    ;; Validate assignment status
    (asserts! (is-eq (get status assignment) REVIEW_STATUS_IN_PROGRESS) ERR_INVALID_ASSIGNMENT)
    (asserts! (<= current-block (get deadline assignment)) ERR_REVIEW_DEADLINE_PASSED)
    
    ;; Validate scores
    (asserts! (and (>= overall-score MIN_SCORE) (<= overall-score MAX_SCORE)) ERR_INVALID_SCORE)
    (asserts! (and (>= novelty-score MIN_SCORE) (<= novelty-score MAX_SCORE)) ERR_INVALID_SCORE)
    (asserts! (and (>= methodology-score MIN_SCORE) (<= methodology-score MAX_SCORE)) ERR_INVALID_SCORE)
    (asserts! (and (>= clarity-score MIN_SCORE) (<= clarity-score MAX_SCORE)) ERR_INVALID_SCORE)
    (asserts! (and (>= technical-score MIN_SCORE) (<= technical-score MAX_SCORE)) ERR_INVALID_SCORE)
    (asserts! (and (>= reproducibility-score MIN_SCORE) (<= reproducibility-score MAX_SCORE)) ERR_INVALID_SCORE)
    (asserts! (and (>= ethics-score MIN_SCORE) (<= ethics-score MAX_SCORE)) ERR_INVALID_SCORE)
    (asserts! (and (>= recommendation u1) (<= recommendation u4)) ERR_INVALID_SCORE)
    (asserts! (and (>= confidence-level u1) (<= confidence-level u5)) ERR_INVALID_SCORE)
    
    ;; Check comment length
    (asserts! (<= (len comments) MAX_REVIEW_COMMENT_LENGTH) ERR_INVALID_ASSIGNMENT)
    
    ;; Submit review
    (map-set reviews review-key {
      submission-date: current-block,
      overall-score: overall-score,
      novelty-score: novelty-score,
      methodology-score: methodology-score,
      clarity-score: clarity-score,
      technical-score: technical-score,
      reproducibility-score: reproducibility-score,
      ethics-score: ethics-score,
      comments: comments,
      recommendation: recommendation,
      confidence-level: confidence-level,
      review-quality-score: u0, ;; To be calculated later
      is-anonymous: is-anonymous
    })
    
    ;; Update assignment status
    (map-set review-assignments review-key
      (merge assignment {
        status: REVIEW_STATUS_SUBMITTED
      })
    )
    
    ;; Update reviewer stats
    (let (
      (timeliness-bonus (if (<= current-block (- (get deadline assignment) u1440)) ;; 10 days early
        REPUTATION_BONUS_TIMELINESS
        u0
      ))
    )
      (map-set reviewers reviewer
        (merge reviewer-profile {
          completed-reviews: (+ (get completed-reviews reviewer-profile) u1),
          reputation-score: (+ (get reputation-score reviewer-profile) timeliness-bonus),
          last-review-date: current-block
        })
      )
    )
    
    ;; Update paper review summary
    (unwrap! (update-paper-review-summary paper-id) (err u500))
    
    ;; Increment review counter
    (var-set review-counter (+ (var-get review-counter) u1))
    
    (ok true)
  )
)

;; Update paper review summary (helper function)
(define-private (update-paper-review-summary (paper-id uint))
  (let (
    (current-summary (default-to 
      { total-reviewers: u0, completed-reviews: u0, average-score: u0, consensus-recommendation: u0, review-quality-average: u0, last-review-date: u0 }
      (map-get? paper-review-summary paper-id)
    ))
  )
    ;; Simplified update - in practice would calculate actual averages
    (map-set paper-review-summary paper-id
      (merge current-summary {
        completed-reviews: (+ (get completed-reviews current-summary) u1),
        last-review-date: burn-block-height
      })
    )
    (ok true)
  )
)

;; ===============================
;; Quality Assessment Functions
;; ===============================

;; Provide feedback on review quality
(define-public (provide-review-feedback
    (paper-id uint)
    (reviewer principal)
    (quality-rating uint)
    (usefulness-rating uint)
    (thoroughness-rating uint)
    (comments (string-ascii 500))
  )
  (let (
    (feedback-key { paper-id: paper-id, reviewer: reviewer, feedback-by: tx-sender })
  )
    ;; Validate ratings
    (asserts! (and (>= quality-rating u1) (<= quality-rating u10)) ERR_INVALID_SCORE)
    (asserts! (and (>= usefulness-rating u1) (<= usefulness-rating u10)) ERR_INVALID_SCORE)
    (asserts! (and (>= thoroughness-rating u1) (<= thoroughness-rating u10)) ERR_INVALID_SCORE)
    
    ;; Check if review exists
    (asserts! (is-some (map-get? reviews { paper-id: paper-id, reviewer: reviewer })) ERR_REVIEW_NOT_FOUND)
    
    ;; Submit feedback
    (map-set review-feedback feedback-key {
      quality-rating: quality-rating,
      usefulness-rating: usefulness-rating,
      thoroughness-rating: thoroughness-rating,
      feedback-date: burn-block-height,
      comments: comments
    })
    
    (ok true)
  )
)

;; Calculate and update reviewer reputation
(define-public (update-reviewer-reputation (reviewer principal))
  (let (
    (reviewer-profile (unwrap! (map-get? reviewers reviewer) ERR_REVIEWER_NOT_FOUND))
  )
    ;; Only contract owner can trigger reputation updates
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    ;; Simplified reputation calculation - in practice would aggregate feedback
    (let (
      (reputation-bonus REPUTATION_BONUS_QUALITY)
    )
      (map-set reviewers reviewer
        (merge reviewer-profile {
          reputation-score: (+ (get reputation-score reviewer-profile) reputation-bonus)
        })
      )
    )
    
    (ok true)
  )
)

;; ===============================
;; Conflict of Interest Management
;; ===============================

;; Report conflict of interest
(define-public (report-conflict-of-interest
    (paper-id uint)
    (reviewer principal)
    (conflict-type uint)
  )
  (let (
    (conflict-key { paper-id: paper-id, reviewer: reviewer })
  )
    (asserts! (and (>= conflict-type u1) (<= conflict-type u4)) ERR_INVALID_ASSIGNMENT)
    
    (map-set conflict-records conflict-key {
      conflict-type: conflict-type,
      reported-by: tx-sender,
      report-date: burn-block-height,
      verified: false
    })
    
    (ok true)
  )
)

;; ===============================
;; Query Functions
;; ===============================

;; Get reviewer profile
(define-read-only (get-reviewer (reviewer principal))
  (map-get? reviewers reviewer)
)

;; Get review details
(define-read-only (get-review (paper-id uint) (reviewer principal))
  (map-get? reviews { paper-id: paper-id, reviewer: reviewer })
)

;; Get review assignment
(define-read-only (get-assignment (paper-id uint) (reviewer principal))
  (map-get? review-assignments { paper-id: paper-id, reviewer: reviewer })
)

;; Get paper review summary
(define-read-only (get-paper-review-summary (paper-id uint))
  (map-get? paper-review-summary paper-id)
)

;; Get review feedback
(define-read-only (get-review-feedback (paper-id uint) (reviewer principal) (feedback-by principal))
  (map-get? review-feedback { paper-id: paper-id, reviewer: reviewer, feedback-by: feedback-by })
)

;; Get total reviews count
(define-read-only (get-total-reviews)
  (var-get review-counter)
)

;; Check if user is registered reviewer
(define-read-only (is-registered-reviewer (reviewer principal))
  (is-some (map-get? reviewers reviewer))
)

;; Get conflict record
(define-read-only (get-conflict-record (paper-id uint) (reviewer principal))
  (map-get? conflict-records { paper-id: paper-id, reviewer: reviewer })
)

;; ===============================
;; Administrative Functions
;; ===============================

;; Emergency review withdrawal (admin only)
(define-public (emergency-withdraw-review (paper-id uint) (reviewer principal))
  (let (
    (assignment-key { paper-id: paper-id, reviewer: reviewer })
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    ;; Remove assignment and review if exists
    (map-delete review-assignments assignment-key)
    (map-delete reviews assignment-key)
    
    (ok true)
  )
)

;; Approve review quality (admin)
(define-public (approve-review-quality (paper-id uint) (reviewer principal) (quality-score uint))
  (let (
    (review-key { paper-id: paper-id, reviewer: reviewer })
    (review (unwrap! (map-get? reviews review-key) ERR_REVIEW_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (and (>= quality-score u1) (<= quality-score u10)) ERR_INVALID_SCORE)
    
    ;; Update review quality score
    (map-set reviews review-key
      (merge review {
        review-quality-score: quality-score
      })
    )
    
    (ok true)
  )
)

;; title: review-system
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

