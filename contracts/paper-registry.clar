;; Paper Registry Contract for PeerNet
;; Manages academic paper submissions, metadata, and lifecycle

;; ===============================
;; Constants and Error Codes
;; ===============================

(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_PAPER_NOT_FOUND (err u101))
(define-constant ERR_PAPER_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_STATUS (err u103))
(define-constant ERR_AUTHOR_NOT_FOUND (err u104))
(define-constant ERR_INVALID_CATEGORY (err u105))
(define-constant ERR_VERSION_NOT_FOUND (err u106))
(define-constant ERR_INVALID_VERSION (err u107))
(define-constant ERR_ALREADY_AUTHOR (err u108))

(define-constant MAX_TITLE_LENGTH u200)
(define-constant MAX_ABSTRACT_LENGTH u1000)
(define-constant MAX_AUTHORS_PER_PAPER u10)
(define-constant MIN_REVIEW_PERIOD_BLOCKS u1000) ;; ~1 week at 10 min blocks

;; Contract owner
(define-constant CONTRACT_OWNER tx-sender)

;; Paper status constants
(define-constant STATUS_SUBMITTED u1)
(define-constant STATUS_UNDER_REVIEW u2)
(define-constant STATUS_ACCEPTED u3)
(define-constant STATUS_REJECTED u4)
(define-constant STATUS_WITHDRAWN u5)
(define-constant STATUS_REVISION_REQUIRED u6)

;; Paper category constants
(define-constant CATEGORY_RESEARCH_ARTICLE u1)
(define-constant CATEGORY_REVIEW_PAPER u2)
(define-constant CATEGORY_SHORT_COMMUNICATION u3)
(define-constant CATEGORY_CONFERENCE_PAPER u4)
(define-constant CATEGORY_PREPRINT u5)
(define-constant CATEGORY_THESIS u6)

;; ===============================
;; Data Structures
;; ===============================

;; Paper metadata structure
(define-map papers
  uint ;; paper-id
  {
    title: (string-ascii 200),
    abstract: (string-ascii 1000),
    category: uint,
    primary-author: principal,
    submission-date: uint,
    last-updated: uint,
    current-version: uint,
    status: uint,
    keywords: (list 10 (string-ascii 50)),
    institution: (string-ascii 100),
    field-of-study: (string-ascii 50),
    is-open-access: bool
  }
)

;; Paper counter for unique IDs
(define-data-var paper-counter uint u0)

;; Paper authors mapping (many-to-many)
(define-map paper-authors
  { paper-id: uint, author: principal }
  {
    is-primary: bool,
    contribution-percentage: uint,
    affiliation: (string-ascii 100),
    orcid: (optional (string-ascii 20))
  }
)

;; Author profiles
(define-map author-profiles
  principal
  {
    name: (string-ascii 100),
    institution: (string-ascii 100),
    field: (string-ascii 50),
    email-hash: (buff 32),
    papers-count: uint,
    reputation-score: uint,
    verified: bool,
    registration-date: uint
  }
)

;; Paper versions tracking
(define-map paper-versions
  { paper-id: uint, version: uint }
  {
    version-date: uint,
    changes-summary: (string-ascii 500),
    document-hash: (buff 32),
    approved-by: (optional principal)
  }
)

;; Institution registry
(define-map institutions
  (string-ascii 100)
  {
    verified: bool,
    reputation: uint,
    total-papers: uint,
    contact-info: (string-ascii 200)
  }
)

;; Paper statistics
(define-map paper-stats
  uint ;; paper-id
  {
    views: uint,
    downloads: uint,
    citations: uint,
    reviews-count: uint,
    average-score: uint
  }
)

;; ===============================
;; Author Management Functions
;; ===============================

;; Register new author profile
(define-public (register-author 
    (name (string-ascii 100))
    (institution (string-ascii 100))
    (field (string-ascii 50))
    (email-hash (buff 32))
  )
  (let (
    (author tx-sender)
  )
    (asserts! (is-none (map-get? author-profiles author)) ERR_ALREADY_AUTHOR)
    (asserts! (> (len name) u0) ERR_INVALID_STATUS)
    (asserts! (> (len institution) u0) ERR_INVALID_STATUS)
    
    (map-set author-profiles author {
      name: name,
      institution: institution,
      field: field,
      email-hash: email-hash,
      papers-count: u0,
      reputation-score: u100, ;; Starting reputation
      verified: false,
      registration-date: burn-block-height
    })
    
    ;; Register institution if not exists
    (if (is-none (map-get? institutions institution))
      (map-set institutions institution {
        verified: false,
        reputation: u50,
        total-papers: u0,
        contact-info: ""
      })
      true
    )
    
    (ok true)
  )
)

;; Update author profile
(define-public (update-author-profile
    (name (string-ascii 100))
    (institution (string-ascii 100))
    (field (string-ascii 50))
  )
  (let (
    (author tx-sender)
    (profile (unwrap! (map-get? author-profiles author) ERR_AUTHOR_NOT_FOUND))
  )
    (map-set author-profiles author 
      (merge profile {
        name: name,
        institution: institution,
        field: field
      })
    )
    (ok true)
  )
)

;; Verify author (admin only)
(define-public (verify-author (author principal))
  (let (
    (profile (unwrap! (map-get? author-profiles author) ERR_AUTHOR_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set author-profiles author
      (merge profile { verified: true })
    )
    (ok true)
  )
)

;; ===============================
;; Paper Management Functions
;; ===============================

;; Submit new paper
(define-public (submit-paper
    (title (string-ascii 200))
    (abstract (string-ascii 1000))
    (category uint)
    (keywords (list 10 (string-ascii 50)))
    (field-of-study (string-ascii 50))
    (is-open-access bool)
    (document-hash (buff 32))
  )
  (let (
    (author tx-sender)
    (paper-id (+ (var-get paper-counter) u1))
    (author-profile (unwrap! (map-get? author-profiles author) ERR_AUTHOR_NOT_FOUND))
    (current-block burn-block-height)
  )
    ;; Validate inputs
    (asserts! (and (>= category CATEGORY_RESEARCH_ARTICLE) (<= category CATEGORY_THESIS)) ERR_INVALID_CATEGORY)
    (asserts! (and (> (len title) u0) (<= (len title) MAX_TITLE_LENGTH)) ERR_INVALID_STATUS)
    (asserts! (and (> (len abstract) u0) (<= (len abstract) MAX_ABSTRACT_LENGTH)) ERR_INVALID_STATUS)
    
    ;; Create paper record
    (map-set papers paper-id {
      title: title,
      abstract: abstract,
      category: category,
      primary-author: author,
      submission-date: current-block,
      last-updated: current-block,
      current-version: u1,
      status: STATUS_SUBMITTED,
      keywords: keywords,
      institution: (get institution author-profile),
      field-of-study: field-of-study,
      is-open-access: is-open-access
    })
    
    ;; Add primary author
    (map-set paper-authors { paper-id: paper-id, author: author } {
      is-primary: true,
      contribution-percentage: u100,
      affiliation: (get institution author-profile),
      orcid: none
    })
    
    ;; Create first version
    (map-set paper-versions { paper-id: paper-id, version: u1 } {
      version-date: current-block,
      changes-summary: "Initial submission",
      document-hash: document-hash,
      approved-by: none
    })
    
    ;; Initialize statistics
    (map-set paper-stats paper-id {
      views: u0,
      downloads: u0,
      citations: u0,
      reviews-count: u0,
      average-score: u0
    })
    
    ;; Update counters
    (var-set paper-counter paper-id)
    
    ;; Update author stats
    (map-set author-profiles author
      (merge author-profile {
        papers-count: (+ (get papers-count author-profile) u1)
      })
    )
    
    (ok paper-id)
  )
)

;; Add co-author to paper
(define-public (add-coauthor
    (paper-id uint)
    (coauthor principal)
    (contribution-percentage uint)
    (affiliation (string-ascii 100))
  )
  (let (
    (paper (unwrap! (map-get? papers paper-id) ERR_PAPER_NOT_FOUND))
    (coauthor-profile (unwrap! (map-get? author-profiles coauthor) ERR_AUTHOR_NOT_FOUND))
  )
    ;; Only primary author can add coauthors
    (asserts! (is-eq tx-sender (get primary-author paper)) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? paper-authors { paper-id: paper-id, author: coauthor })) ERR_ALREADY_AUTHOR)
    (asserts! (<= contribution-percentage u100) ERR_INVALID_STATUS)
    
    (map-set paper-authors { paper-id: paper-id, author: coauthor } {
      is-primary: false,
      contribution-percentage: contribution-percentage,
      affiliation: affiliation,
      orcid: none
    })
    
    (ok true)
  )
)

;; Update paper status (admin or primary author)
(define-public (update-paper-status (paper-id uint) (new-status uint))
  (let (
    (paper (unwrap! (map-get? papers paper-id) ERR_PAPER_NOT_FOUND))
  )
    ;; Check authorization
    (asserts! (or 
      (is-eq tx-sender CONTRACT_OWNER)
      (is-eq tx-sender (get primary-author paper))
    ) ERR_UNAUTHORIZED)
    
    ;; Validate status
    (asserts! (and (>= new-status STATUS_SUBMITTED) (<= new-status STATUS_REVISION_REQUIRED)) ERR_INVALID_STATUS)
    
    (map-set papers paper-id
      (merge paper {
        status: new-status,
        last-updated: burn-block-height
      })
    )
    
    (ok true)
  )
)

;; Submit paper revision
(define-public (submit-revision
    (paper-id uint)
    (changes-summary (string-ascii 500))
    (document-hash (buff 32))
  )
  (let (
    (paper (unwrap! (map-get? papers paper-id) ERR_PAPER_NOT_FOUND))
    (new-version (+ (get current-version paper) u1))
    (current-block burn-block-height)
  )
    ;; Only primary author can submit revisions
    (asserts! (is-eq tx-sender (get primary-author paper)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status paper) STATUS_REVISION_REQUIRED) ERR_INVALID_STATUS)
    
    ;; Update paper with new version
    (map-set papers paper-id
      (merge paper {
        current-version: new-version,
        status: STATUS_UNDER_REVIEW,
        last-updated: current-block
      })
    )
    
    ;; Add new version record
    (map-set paper-versions { paper-id: paper-id, version: new-version } {
      version-date: current-block,
      changes-summary: changes-summary,
      document-hash: document-hash,
      approved-by: none
    })
    
    (ok new-version)
  )
)

;; ===============================
;; Statistics and Metrics
;; ===============================

;; Increment paper views
(define-public (increment-views (paper-id uint))
  (let (
    (stats (default-to 
      { views: u0, downloads: u0, citations: u0, reviews-count: u0, average-score: u0 }
      (map-get? paper-stats paper-id)
    ))
  )
    (asserts! (is-some (map-get? papers paper-id)) ERR_PAPER_NOT_FOUND)
    
    (map-set paper-stats paper-id
      (merge stats {
        views: (+ (get views stats) u1)
      })
    )
    
    (ok true)
  )
)

;; Update citation count
(define-public (update-citations (paper-id uint) (citation-count uint))
  (let (
    (paper (unwrap! (map-get? papers paper-id) ERR_PAPER_NOT_FOUND))
    (stats (default-to 
      { views: u0, downloads: u0, citations: u0, reviews-count: u0, average-score: u0 }
      (map-get? paper-stats paper-id)
    ))
  )
    ;; Only contract owner can update citations
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set paper-stats paper-id
      (merge stats {
        citations: citation-count
      })
    )
    
    (ok true)
  )
)

;; ===============================
;; Query Functions
;; ===============================

;; Get paper details
(define-read-only (get-paper (paper-id uint))
  (map-get? papers paper-id)
)

;; Get author profile
(define-read-only (get-author-profile (author principal))
  (map-get? author-profiles author)
)

;; Get paper statistics
(define-read-only (get-paper-stats (paper-id uint))
  (map-get? paper-stats paper-id)
)

;; Get paper version info
(define-read-only (get-paper-version (paper-id uint) (version uint))
  (map-get? paper-versions { paper-id: paper-id, version: version })
)

;; Get author role in paper
(define-read-only (get-author-role (paper-id uint) (author principal))
  (map-get? paper-authors { paper-id: paper-id, author: author })
)

;; Get current paper count
(define-read-only (get-paper-count)
  (var-get paper-counter)
)

;; Get institution info
(define-read-only (get-institution-info (institution (string-ascii 100)))
  (map-get? institutions institution)
)

;; Check if author exists
(define-read-only (is-registered-author (author principal))
  (is-some (map-get? author-profiles author))
)

;; Get papers by status
(define-read-only (get-papers-by-status (status uint))
  ;; This would require iteration in a real implementation
  ;; For simplicity, returning paper count as placeholder
  (var-get paper-counter)
)

;; ===============================
;; Administrative Functions
;; ===============================

;; Verify institution (admin only)
(define-public (verify-institution 
    (institution (string-ascii 100))
    (contact-info (string-ascii 200))
  )
  (let (
    (inst-data (unwrap! (map-get? institutions institution) ERR_AUTHOR_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set institutions institution
      (merge inst-data {
        verified: true,
        contact-info: contact-info
      })
    )
    
    (ok true)
  )
)

;; Emergency paper withdrawal (admin only)
(define-public (emergency-withdraw-paper (paper-id uint))
  (let (
    (paper (unwrap! (map-get? papers paper-id) ERR_PAPER_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set papers paper-id
      (merge paper {
        status: STATUS_WITHDRAWN,
        last-updated: burn-block-height
      })
    )
    
    (ok true)
  )
)

;; title: paper-registry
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

