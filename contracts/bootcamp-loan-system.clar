;; Bootcamp Financing Smart Contract
;; Income-Share Agreement (ISA) system for bootcamp students

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-insufficient-collateral (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-loan-not-active (err u106))
(define-constant err-already-paid (err u107))
(define-constant err-below-threshold (err u108))
(define-constant err-invalid-status (err u109))
(define-constant err-payment-failed (err u110))
(define-constant err-not-completed (err u111))
(define-constant err-provider-inactive (err u112))
(define-constant err-collateral-locked (err u113))

;; Minimum collateral ratio (50% of loan amount)
(define-constant min-collateral-ratio u50)

;; Maximum loan term in months
(define-constant max-loan-term u60)

;; Grace period in months after bootcamp completion
(define-constant grace-period-months u6)

;; Data Variables
(define-data-var loan-id-nonce uint u0)
(define-data-var provider-id-nonce uint u0)
(define-data-var payment-id-nonce uint u0)
(define-data-var contract-paused bool false)
(define-data-var total-loans-issued uint u0)
(define-data-var total-amount-disbursed uint u0)
(define-data-var total-amount-repaid uint u0)

;; Loan status constants
(define-constant status-pending u0)
(define-constant status-active u1)
(define-constant status-in-grace u2)
(define-constant status-repaying u3)
(define-constant status-completed u4)
(define-constant status-defaulted u5)

;; Data Maps

;; Stores loan agreement details
(define-map loan-agreements
  uint
  {
    student: principal,
    provider-id: uint,
    loan-amount: uint,
    collateral-amount: uint,
    income-threshold: uint,
    repayment-percentage: uint,
    total-repaid: uint,
    start-block: uint,
    completion-block: (optional uint),
    status: uint,
    monthly-payment-due: uint,
    grace-period-end: (optional uint),
    loan-term-months: uint,
    payments-made: uint
  }
)

;; Stores bootcamp provider information
(define-map bootcamp-providers
  uint
  {
    provider: principal,
    name: (string-ascii 100),
    tuition-amount: uint,
    completion-rate: uint,
    total-students: uint,
    successful-graduates: uint,
    active: bool,
    registration-block: uint
  }
)

;; Tracks individual payment records
(define-map payment-records
  uint
  {
    loan-id: uint,
    payment-amount: uint,
    payment-block: uint,
    reported-income: uint,
    payment-number: uint
  }
)

;; Stores current employment status for students
(define-map employment-status
  principal
  {
    loan-id: uint,
    employed: bool,
    monthly-income: uint,
    last-updated: uint,
    employer-verified: bool
  }
)

;; Maps students to their active loans
(define-map student-loans
  principal
  uint
)

;; Maps providers to their details
(define-map provider-principals
  principal
  uint
)

;; Tracks collateral deposits
(define-map collateral-deposits
  uint
  {
    amount: uint,
    locked: bool,
    release-block: (optional uint)
  }
)

;; Read-only functions

(define-read-only (get-loan-details (loan-id uint))
  (map-get? loan-agreements loan-id)
)

(define-read-only (get-provider-details (provider-id uint))
  (map-get? bootcamp-providers provider-id)
)

(define-read-only (get-payment-record (payment-id uint))
  (map-get? payment-records payment-id)
)

(define-read-only (get-employment-status (student principal))
  (map-get? employment-status student)
)

(define-read-only (get-student-loan-id (student principal))
  (map-get? student-loans student)
)

(define-read-only (get-provider-id (provider principal))
  (map-get? provider-principals provider)
)

(define-read-only (get-collateral-info (loan-id uint))
  (map-get? collateral-deposits loan-id)
)

(define-read-only (get-contract-stats)
  {
    total-loans: (var-get total-loans-issued),
    total-disbursed: (var-get total-amount-disbursed),
    total-repaid: (var-get total-amount-repaid),
    contract-paused: (var-get contract-paused)
  }
)

(define-read-only (calculate-payment-amount (income uint) (threshold uint) (percentage uint))
  (if (> income threshold)
    (/ (* (- income threshold) percentage) u100)
    u0
  )
)

(define-read-only (is-loan-active (loan-id uint))
  (match (map-get? loan-agreements loan-id)
    loan (or 
      (is-eq (get status loan) status-active)
      (is-eq (get status loan) status-in-grace)
      (is-eq (get status loan) status-repaying)
    )
    false
  )
)

;; Private functions

(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (validate-collateral-ratio (loan-amount uint) (collateral uint))
  (>= (* collateral u100) (* loan-amount min-collateral-ratio))
)

;; Public functions

;; Register a new bootcamp provider
(define-public (register-bootcamp-provider (name (string-ascii 100)) (tuition uint))
  (let
    (
      (new-provider-id (+ (var-get provider-id-nonce) u1))
    )
    (asserts! (not (var-get contract-paused)) err-invalid-status)
    (asserts! (> tuition u0) err-invalid-amount)
    (asserts! (is-none (map-get? provider-principals tx-sender)) err-already-exists)
    
    (map-set bootcamp-providers
      new-provider-id
      {
        provider: tx-sender,
        name: name,
        tuition-amount: tuition,
        completion-rate: u0,
        total-students: u0,
        successful-graduates: u0,
        active: true,
        registration-block: stacks-block-height
      }
    )
    
    (map-set provider-principals tx-sender new-provider-id)
    (var-set provider-id-nonce new-provider-id)
    (ok new-provider-id)
  )
)

;; Update bootcamp provider information
(define-public (update-provider-tuition (tuition uint))
  (let
    (
      (provider-id (unwrap! (map-get? provider-principals tx-sender) err-not-found))
      (provider-data (unwrap! (map-get? bootcamp-providers provider-id) err-not-found))
    )
    (asserts! (> tuition u0) err-invalid-amount)
    (asserts! (get active provider-data) err-provider-inactive)
    
    (map-set bootcamp-providers
      provider-id
      (merge provider-data { tuition-amount: tuition })
    )
    (ok true)
  )
)

;; Create a new loan application with collateral
(define-public (create-loan-application 
    (provider-id uint)
    (loan-amount uint)
    (income-threshold uint)
    (repayment-percentage uint)
    (loan-term-months uint)
  )
  (let
    (
      (new-loan-id (+ (var-get loan-id-nonce) u1))
      (provider (unwrap! (map-get? bootcamp-providers provider-id) err-not-found))
      (collateral-required (/ (* loan-amount min-collateral-ratio) u100))
    )
    (asserts! (not (var-get contract-paused)) err-invalid-status)
    (asserts! (is-none (map-get? student-loans tx-sender)) err-already-exists)
    (asserts! (get active provider) err-provider-inactive)
    (asserts! (is-eq loan-amount (get tuition-amount provider)) err-invalid-amount)
    (asserts! (> repayment-percentage u0) err-invalid-amount)
    (asserts! (<= repayment-percentage u20) err-invalid-amount)
    (asserts! (<= loan-term-months max-loan-term) err-invalid-amount)
    (asserts! (> income-threshold u0) err-invalid-amount)
    
    ;; Transfer collateral from student
    (try! (stx-transfer? collateral-required tx-sender (as-contract tx-sender)))
    
    ;; Create loan agreement
    (map-set loan-agreements
      new-loan-id
      {
        student: tx-sender,
        provider-id: provider-id,
        loan-amount: loan-amount,
        collateral-amount: collateral-required,
        income-threshold: income-threshold,
        repayment-percentage: repayment-percentage,
        total-repaid: u0,
        start-block: stacks-block-height,
        completion-block: none,
        status: status-pending,
        monthly-payment-due: u0,
        grace-period-end: none,
        loan-term-months: loan-term-months,
        payments-made: u0
      }
    )
    
    ;; Store collateral info
    (map-set collateral-deposits
      new-loan-id
      {
        amount: collateral-required,
        locked: true,
        release-block: none
      }
    )
    
    (map-set student-loans tx-sender new-loan-id)
    (var-set loan-id-nonce new-loan-id)
    (ok new-loan-id)
  )
)

;; Approve loan and disburse funds
(define-public (approve-loan (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loan-agreements loan-id) err-not-found))
      (provider-data (unwrap! (map-get? bootcamp-providers (get provider-id loan)) err-not-found))
    )
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (is-eq (get status loan) status-pending) err-invalid-status)
    
    ;; Transfer tuition to bootcamp provider
    (try! (as-contract (stx-transfer? (get loan-amount loan) tx-sender (get provider provider-data))))
    
    ;; Update loan status to active
    (map-set loan-agreements
      loan-id
      (merge loan { status: status-active })
    )
    
    ;; Update provider stats
    (map-set bootcamp-providers
      (get provider-id loan)
      (merge provider-data { total-students: (+ (get total-students provider-data) u1) })
    )
    
    ;; Update contract stats
    (var-set total-loans-issued (+ (var-get total-loans-issued) u1))
    (var-set total-amount-disbursed (+ (var-get total-amount-disbursed) (get loan-amount loan)))
    
    (ok true)
  )
)

;; Report bootcamp completion
(define-public (report-completion (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loan-agreements loan-id) err-not-found))
      (grace-end (+ stacks-block-height (* grace-period-months u144)))
    )
    (asserts! (is-eq tx-sender (get student loan)) err-unauthorized)
    (asserts! (is-eq (get status loan) status-active) err-invalid-status)
    
    (map-set loan-agreements
      loan-id
      (merge loan {
        completion-block: (some stacks-block-height),
        status: status-in-grace,
        grace-period-end: (some grace-end)
      })
    )
    (ok true)
  )
)

;; Report employment status and income
(define-public (report-employment (monthly-income uint) (employed bool))
  (let
    (
      (loan-id (unwrap! (map-get? student-loans tx-sender) err-not-found))
      (loan (unwrap! (map-get? loan-agreements loan-id) err-not-found))
    )
    (asserts! (or 
      (is-eq (get status loan) status-in-grace)
      (is-eq (get status loan) status-repaying)
    ) err-invalid-status)
    
    (map-set employment-status
      tx-sender
      {
        loan-id: loan-id,
        employed: employed,
        monthly-income: monthly-income,
        last-updated: stacks-block-height,
        employer-verified: false
      }
    )
    
    ;; If in grace period and employed above threshold, move to repaying
    (if (and 
      (is-eq (get status loan) status-in-grace)
      employed
      (>= monthly-income (get income-threshold loan))
    )
      (begin
        (map-set loan-agreements
          loan-id
          (merge loan { status: status-repaying })
        )
        (ok true)
      )
      (ok true)
    )
  )
)

;; Process monthly payment
(define-public (process-monthly-payment)
  (let
    (
      (loan-id (unwrap! (map-get? student-loans tx-sender) err-not-found))
      (loan (unwrap! (map-get? loan-agreements loan-id) err-not-found))
      (employment (unwrap! (map-get? employment-status tx-sender) err-not-found))
      (payment-amount (calculate-payment-amount 
        (get monthly-income employment)
        (get income-threshold loan)
        (get repayment-percentage loan)
      ))
      (new-payment-id (+ (var-get payment-id-nonce) u1))
      (new-total-repaid (+ (get total-repaid loan) payment-amount))
    )
    (asserts! (is-eq (get status loan) status-repaying) err-loan-not-active)
    (asserts! (get employed employment) err-below-threshold)
    (asserts! (>= (get monthly-income employment) (get income-threshold loan)) err-below-threshold)
    (asserts! (> payment-amount u0) err-invalid-amount)
    
    ;; Transfer payment to contract
    (try! (stx-transfer? payment-amount tx-sender (as-contract tx-sender)))
    
    ;; Record payment
    (map-set payment-records
      new-payment-id
      {
        loan-id: loan-id,
        payment-amount: payment-amount,
        payment-block: stacks-block-height,
        reported-income: (get monthly-income employment),
        payment-number: (+ (get payments-made loan) u1)
      }
    )
    
    ;; Update loan
    (map-set loan-agreements
      loan-id
      (merge loan {
        total-repaid: new-total-repaid,
        payments-made: (+ (get payments-made loan) u1)
      })
    )
    
    (var-set payment-id-nonce new-payment-id)
    (var-set total-amount-repaid (+ (var-get total-amount-repaid) payment-amount))
    
    ;; Check if loan is fully repaid
    (if (>= new-total-repaid (get loan-amount loan))
      (complete-loan loan-id)
      (ok true)
    )
  )
)

;; Complete loan and release collateral
(define-public (complete-loan (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loan-agreements loan-id) err-not-found))
      (collateral (unwrap! (map-get? collateral-deposits loan-id) err-not-found))
      (provider-data (unwrap! (map-get? bootcamp-providers (get provider-id loan)) err-not-found))
    )
    (asserts! 
      (or 
        (is-eq tx-sender (get student loan))
        (is-contract-owner)
      )
      err-unauthorized
    )
    (asserts! (>= (get total-repaid loan) (get loan-amount loan)) err-not-completed)
    (asserts! (get locked collateral) err-collateral-locked)
    
    ;; Release collateral to student
    (try! (as-contract (stx-transfer? (get amount collateral) tx-sender (get student loan))))
    
    ;; Update loan status
    (map-set loan-agreements
      loan-id
      (merge loan { status: status-completed })
    )
    
    ;; Update collateral status
    (map-set collateral-deposits
      loan-id
      (merge collateral {
        locked: false,
        release-block: (some stacks-block-height)
      })
    )
    
    ;; Update provider stats
    (map-set bootcamp-providers
      (get provider-id loan)
      (merge provider-data {
        successful-graduates: (+ (get successful-graduates provider-data) u1)
      })
    )
    
    (ok true)
  )
)

;; Administrative function to pause contract
(define-public (pause-contract)
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (var-set contract-paused true)
    (ok true)
  )
)

;; Administrative function to unpause contract
(define-public (unpause-contract)
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (var-set contract-paused false)
    (ok true)
  )
)

;; Deactivate bootcamp provider
(define-public (deactivate-provider (provider-id uint))
  (let
    (
      (provider-data (unwrap! (map-get? bootcamp-providers provider-id) err-not-found))
    )
    (asserts! (is-contract-owner) err-owner-only)
    (map-set bootcamp-providers
      provider-id
      (merge provider-data { active: false })
    )
    (ok true)
  )
)

;; title: bootcamp-loan-system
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

