;; Aid Distribution Contract
;; Coordinates transparent aid allocation with verified beneficiary identification
;; and need-based distribution, donor fund tracking, volunteer coordination

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-ALREADY-EXISTS (err u202))
(define-constant ERR-INSUFFICIENT-FUNDS (err u203))
(define-constant ERR-INVALID-AMOUNT (err u204))
(define-constant ERR-ALREADY-DISTRIBUTED (err u205))
(define-constant ERR-INVALID-STATUS (err u206))

;; Data Variables
(define-data-var beneficiary-counter uint u0)
(define-data-var aid-package-counter uint u0)
(define-data-var donation-counter uint u0)
(define-data-var volunteer-counter uint u0)
(define-data-var distribution-counter uint u0)

;; Data Maps
(define-map beneficiaries 
  { beneficiary-id: uint }
  {
    address: principal,
    name: (string-ascii 100),
    location: (string-ascii 200),
    family-size: uint,
    needs: (list 10 (string-ascii 50)),
    priority-score: uint,
    verified: bool,
    registration-date: uint,
    aid-received: (list 20 uint),
    status: (string-ascii 20)
  }
)

(define-map aid-packages 
  { package-id: uint }
  {
    package-type: (string-ascii 50),
    contents: (list 20 (string-ascii 100)),
    value: uint,
    disaster-id: uint,
    created-by: principal,
    created-at: uint,
    target-beneficiaries: uint,
    distributed-count: uint,
    status: (string-ascii 20)
  }
)

(define-map donations 
  { donation-id: uint }
  {
    donor: principal,
    amount: uint,
    disaster-id: (optional uint),
    donation-type: (string-ascii 50),
    message: (string-ascii 200),
    donated-at: uint,
    allocated-amount: uint,
    usage-tracking: (list 10 uint),
    transparency-report: (string-ascii 500)
  }
)

(define-map volunteers 
  { volunteer-id: uint }
  {
    address: principal,
    name: (string-ascii 100),
    skills: (list 10 (string-ascii 50)),
    availability: bool,
    location: (string-ascii 200),
    contact: (string-ascii 100),
    assigned-tasks: (list 20 uint),
    completed-tasks: uint,
    rating: uint
  }
)

(define-map distributions 
  { distribution-id: uint }
  {
    package-id: uint,
    beneficiary-id: uint,
    volunteer-id: (optional uint),
    distributed-at: uint,
    distributed-by: principal,
    quantity: uint,
    verification-status: (string-ascii 20),
    impact-notes: (string-ascii 300)
  }
)

(define-map analytics 
  { metric-type: (string-ascii 50) }
  {
    total-count: uint,
    total-value: uint,
    last-updated: uint,
    additional-data: (string-ascii 200)
  }
)

;; Public Functions

;; Register new beneficiary
(define-public (register-beneficiary 
    (name (string-ascii 100))
    (location (string-ascii 200))
    (family-size uint)
    (needs (list 10 (string-ascii 50)))
    (priority-score uint)
  )
  (let (
    (beneficiary-id (+ (var-get beneficiary-counter) u1))
    (current-time (unwrap-panic (get-stacks-block-info? time u0)))
  )
    (asserts! (<= priority-score u10) ERR-INVALID-AMOUNT)
    (asserts! (> family-size u0) ERR-INVALID-AMOUNT)
    
    (map-set beneficiaries 
      { beneficiary-id: beneficiary-id }
      {
        address: tx-sender,
        name: name,
        location: location,
        family-size: family-size,
        needs: needs,
        priority-score: priority-score,
        verified: false,
        registration-date: current-time,
        aid-received: (list),
        status: "registered"
      }
    )
    
    (var-set beneficiary-counter beneficiary-id)
    (update-analytics "beneficiaries" u1 u0)
    (print { event: "beneficiary-registered", beneficiary-id: beneficiary-id })
    (ok beneficiary-id)
  )
)

;; Create aid package
(define-public (create-aid-package 
    (package-type (string-ascii 50))
    (contents (list 20 (string-ascii 100)))
    (value uint)
    (disaster-id uint)
    (target-beneficiaries uint)
  )
  (let (
    (package-id (+ (var-get aid-package-counter) u1))
    (current-time (unwrap-panic (get-stacks-block-info? time u0)))
  )
    (asserts! (is-authorized-distributor tx-sender) ERR-UNAUTHORIZED)
    (asserts! (> value u0) ERR-INVALID-AMOUNT)
    (asserts! (> target-beneficiaries u0) ERR-INVALID-AMOUNT)
    
    (map-set aid-packages 
      { package-id: package-id }
      {
        package-type: package-type,
        contents: contents,
        value: value,
        disaster-id: disaster-id,
        created-by: tx-sender,
        created-at: current-time,
        target-beneficiaries: target-beneficiaries,
        distributed-count: u0,
        status: "available"
      }
    )
    
    (var-set aid-package-counter package-id)
    (update-analytics "packages" u1 value)
    (print { event: "aid-package-created", package-id: package-id, value: value })
    (ok package-id)
  )
)

;; Distribute aid to beneficiary
(define-public (distribute-aid 
    (package-id uint)
    (beneficiary-id uint)
    (volunteer-id (optional uint))
    (quantity uint)
    (impact-notes (string-ascii 300))
  )
  (let (
    (package (unwrap! (map-get? aid-packages { package-id: package-id }) ERR-NOT-FOUND))
    (beneficiary (unwrap! (map-get? beneficiaries { beneficiary-id: beneficiary-id }) ERR-NOT-FOUND))
    (distribution-id (+ (var-get distribution-counter) u1))
    (current-time (unwrap-panic (get-stacks-block-info? time u0)))
  )
    (asserts! (is-authorized-distributor tx-sender) ERR-UNAUTHORIZED)
    (asserts! (get verified beneficiary) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status package) "available") ERR-INVALID-STATUS)
    (asserts! (> quantity u0) ERR-INVALID-AMOUNT)
    
    ;; Record distribution
    (map-set distributions 
      { distribution-id: distribution-id }
      {
        package-id: package-id,
        beneficiary-id: beneficiary-id,
        volunteer-id: volunteer-id,
        distributed-at: current-time,
        distributed-by: tx-sender,
        quantity: quantity,
        verification-status: "distributed",
        impact-notes: impact-notes
      }
    )
    
    ;; Update package distributed count
    (map-set aid-packages 
      { package-id: package-id }
      (merge package { distributed-count: (+ (get distributed-count package) u1) })
    )
    
    ;; Update beneficiary aid received
    (map-set beneficiaries 
      { beneficiary-id: beneficiary-id }
      (merge beneficiary { 
        aid-received: (unwrap-panic (as-max-len? (append (get aid-received beneficiary) distribution-id) u20)),
        status: "aided"
      })
    )
    
    (var-set distribution-counter distribution-id)
    (update-analytics "distributions" u1 (get value package))
    (print { event: "aid-distributed", distribution-id: distribution-id, beneficiary: beneficiary-id })
    (ok distribution-id)
  )
)

;; Track donation
(define-public (track-donation 
    (amount uint)
    (disaster-id (optional uint))
    (donation-type (string-ascii 50))
    (message (string-ascii 200))
  )
  (let (
    (donation-id (+ (var-get donation-counter) u1))
    (current-time (unwrap-panic (get-stacks-block-info? time u0)))
  )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    (map-set donations 
      { donation-id: donation-id }
      {
        donor: tx-sender,
        amount: amount,
        disaster-id: disaster-id,
        donation-type: donation-type,
        message: message,
        donated-at: current-time,
        allocated-amount: u0,
        usage-tracking: (list),
        transparency-report: ""
      }
    )
    
    (var-set donation-counter donation-id)
    (update-analytics "donations" u1 amount)
    (print { event: "donation-tracked", donation-id: donation-id, amount: amount })
    (ok donation-id)
  )
)

;; Register volunteer
(define-public (register-volunteer 
    (name (string-ascii 100))
    (skills (list 10 (string-ascii 50)))
    (location (string-ascii 200))
    (contact (string-ascii 100))
  )
  (let (
    (volunteer-id (+ (var-get volunteer-counter) u1))
  )
    (map-set volunteers 
      { volunteer-id: volunteer-id }
      {
        address: tx-sender,
        name: name,
        skills: skills,
        availability: true,
        location: location,
        contact: contact,
        assigned-tasks: (list),
        completed-tasks: u0,
        rating: u5
      }
    )
    
    (var-set volunteer-counter volunteer-id)
    (update-analytics "volunteers" u1 u0)
    (print { event: "volunteer-registered", volunteer-id: volunteer-id })
    (ok volunteer-id)
  )
)

;; Verify beneficiary
(define-public (verify-beneficiary (beneficiary-id uint))
  (let (
    (beneficiary (unwrap! (map-get? beneficiaries { beneficiary-id: beneficiary-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-authorized-distributor tx-sender) ERR-UNAUTHORIZED)
    
    (map-set beneficiaries 
      { beneficiary-id: beneficiary-id }
      (merge beneficiary { verified: true, status: "verified" })
    )
    
    (print { event: "beneficiary-verified", beneficiary-id: beneficiary-id })
    (ok true)
  )
)

;; Update donation usage transparency
(define-public (update-donation-transparency 
    (donation-id uint)
    (allocated-amount uint)
    (usage-tracking (list 10 uint))
    (transparency-report (string-ascii 500))
  )
  (let (
    (donation (unwrap! (map-get? donations { donation-id: donation-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-authorized-distributor tx-sender) ERR-UNAUTHORIZED)
    (asserts! (<= allocated-amount (get amount donation)) ERR-INVALID-AMOUNT)
    
    (map-set donations 
      { donation-id: donation-id }
      (merge donation {
        allocated-amount: allocated-amount,
        usage-tracking: usage-tracking,
        transparency-report: transparency-report
      })
    )
    
    (print { event: "donation-transparency-updated", donation-id: donation-id })
    (ok true)
  )
)

;; Private Functions

(define-private (is-authorized-distributor (user principal))
  (or 
    (is-eq user CONTRACT-OWNER)
    (is-verified-coordinator user)
  )
)

(define-private (is-verified-coordinator (user principal))
  true ;; Simplified implementation - would check coordinator registry
)

(define-private (update-analytics (metric-type (string-ascii 50)) (count-increment uint) (value-increment uint))
  (let (
    (current-metric (default-to 
      { total-count: u0, total-value: u0, last-updated: u0, additional-data: "" }
      (map-get? analytics { metric-type: metric-type })
    ))
    (current-time (unwrap-panic (get-stacks-block-info? time u0)))
  )
    (map-set analytics 
      { metric-type: metric-type }
      {
        total-count: (+ (get total-count current-metric) count-increment),
        total-value: (+ (get total-value current-metric) value-increment),
        last-updated: current-time,
        additional-data: (get additional-data current-metric)
      }
    )
  )
)

;; Read-only functions

(define-read-only (get-beneficiary (beneficiary-id uint))
  (map-get? beneficiaries { beneficiary-id: beneficiary-id })
)

(define-read-only (get-aid-package (package-id uint))
  (map-get? aid-packages { package-id: package-id })
)

(define-read-only (get-donation (donation-id uint))
  (map-get? donations { donation-id: donation-id })
)

(define-read-only (get-volunteer (volunteer-id uint))
  (map-get? volunteers { volunteer-id: volunteer-id })
)

(define-read-only (get-distribution (distribution-id uint))
  (map-get? distributions { distribution-id: distribution-id })
)

(define-read-only (get-analytics (metric-type (string-ascii 50)))
  (map-get? analytics { metric-type: metric-type })
)

(define-read-only (get-beneficiary-count)
  (var-get beneficiary-counter)
)

(define-read-only (get-aid-package-count)
  (var-get aid-package-counter)
)

(define-read-only (get-donation-count)
  (var-get donation-counter)
)

(define-read-only (get-volunteer-count)
  (var-get volunteer-counter)
)

(define-read-only (get-distribution-count)
  (var-get distribution-counter)
)

(define-read-only (is-distributor-authorized (user principal))
  (is-authorized-distributor user)
)

;; title: aid-distribution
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

