;; Carbon Credit Marketplace Contract
;; A verified carbon offset trading platform with transparent impact measurement

;; Define the carbon credit token
(define-fungible-token carbon-credit)

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-insufficient-balance (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-invalid-project (err u104))
(define-constant err-credit-already-retired (err u105))

;; Token metadata
(define-data-var token-name (string-ascii 32) "Carbon Credit Token")
(define-data-var token-symbol (string-ascii 10) "CCT")
(define-data-var total-credits-issued uint u0)
(define-data-var total-credits-retired uint u0)

;; Carbon project registry
(define-map carbon-projects
  uint  ;; project-id
  {
    project-name: (string-ascii 64),
    co2-tons-per-credit: uint,
    verification-standard: (string-ascii 32),
    project-type: (string-ascii 32),
    location: (string-ascii 64),
    is-verified: bool,
    issuer: principal
  }
)

;; Credit retirement tracking
(define-map retired-credits
  uint  ;; retirement-id
  {
    project-id: uint,
    credits-retired: uint,
    retirement-reason: (string-ascii 128),
    retired-by: principal,
    retirement-date: uint
  }
)

;; Counters
(define-data-var next-project-id uint u1)
(define-data-var next-retirement-id uint u1)

;; Function 1: Issue Carbon Credits
;; Allows verified project owners to mint carbon credits for their environmental projects
(define-public (issue-carbon-credits (project-id uint) (credits-amount uint) (recipient principal))
  (let (
    (project-info (unwrap! (map-get? carbon-projects project-id) err-invalid-project))
  )
    ;; Verify project exists and is verified
    (asserts! (get is-verified project-info) err-not-authorized)
    ;; Only project issuer or contract owner can issue credits
    (asserts! (or 
      (is-eq tx-sender (get issuer project-info))
      (is-eq tx-sender contract-owner)
    ) err-not-authorized)
    (asserts! (> credits-amount u0) err-invalid-amount)
    
    ;; Mint the carbon credits
    (try! (ft-mint? carbon-credit credits-amount recipient))
    
    ;; Update total credits issued
    (var-set total-credits-issued (+ (var-get total-credits-issued) credits-amount))
    
    ;; Print event for transparency
    (print {
      action: "credits-issued",
      project-id: project-id,
      credits-amount: credits-amount,
      recipient: recipient,
      co2-impact: (* credits-amount (get co2-tons-per-credit project-info))
    })
    
    (ok credits-amount)
  )
)

;; Function 2: Retire Carbon Credits
;; Permanently removes credits from circulation to offset carbon emissions
(define-public (retire-carbon-credits (credits-amount uint) (project-id uint) (retirement-reason (string-ascii 128)))
  (let (
    (project-info (unwrap! (map-get? carbon-projects project-id) err-invalid-project))
    (retirement-id (var-get next-retirement-id))
    (current-balance (ft-get-balance carbon-credit tx-sender))
  )
    ;; Verify sufficient balance
    (asserts! (>= current-balance credits-amount) err-insufficient-balance)
    (asserts! (> credits-amount u0) err-invalid-amount)
    
    ;; Burn the credits (permanent retirement)
    (try! (ft-burn? carbon-credit credits-amount tx-sender))
    
    ;; Record retirement details
    (map-set retired-credits retirement-id {
      project-id: project-id,
      credits-retired: credits-amount,
      retirement-reason: retirement-reason,
      retired-by: tx-sender,
      retirement-date: stacks-block-height
    })
    
    ;; Update counters
    (var-set total-credits-retired (+ (var-get total-credits-retired) credits-amount))
    (var-set next-retirement-id (+ retirement-id u1))
    
    ;; Print retirement event for transparency
    (print {
      action: "credits-retired",
      retirement-id: retirement-id,
      project-id: project-id,
      credits-retired: credits-amount,
      co2-offset: (* credits-amount (get co2-tons-per-credit project-info)),
      retired-by: tx-sender,
      reason: retirement-reason
    })
    
    (ok retirement-id)
  )
)

;; Read-only functions for transparency

;; Get carbon project details
(define-read-only (get-project-info (project-id uint))
  (map-get? carbon-projects project-id)
)

;; Get retirement details
(define-read-only (get-retirement-info (retirement-id uint))
  (map-get? retired-credits retirement-id)
)

;; Get user's carbon credit balance
(define-read-only (get-credit-balance (account principal))
  (ok (ft-get-balance carbon-credit account))
)

;; Get marketplace statistics
(define-read-only (get-marketplace-stats)
  (ok {
    total-credits-issued: (var-get total-credits-issued),
    total-credits-retired: (var-get total-credits-retired),
    active-credits: (- (var-get total-credits-issued) (var-get total-credits-retired)),
    next-project-id: (var-get next-project-id),
    next-retirement-id: (var-get next-retirement-id)
  })
)

;; Administrative function to register new carbon projects (contract owner only)
(define-public (register-carbon-project 
  (project-name (string-ascii 64))
  (co2-tons-per-credit uint)
  (verification-standard (string-ascii 32))
  (project-type (string-ascii 32))
  (location (string-ascii 64))
  (issuer principal))
  (let (
    (project-id (var-get next-project-id))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set carbon-projects project-id {
      project-name: project-name,
      co2-tons-per-credit: co2-tons-per-credit,
      verification-standard: verification-standard,
      project-type: project-type,
      location: location,
      is-verified: true,
      issuer: issuer
    })
    
    (var-set next-project-id (+ project-id u1))
    
    (print {
      action: "project-registered",
      project-id: project-id,
      project-name: project-name,
      issuer: issuer
    })
    
    (ok project-id)
  )
)