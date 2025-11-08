;; Public Art Installation Registry Smart Contract
;; Catalogs public artworks, coordinates maintenance, manages artist contracts, tracks condition assessments, and documents restoration

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-data (err u104))
(define-constant err-contract-completed (err u105))
(define-constant err-payment-failed (err u106))
(define-constant err-restoration-active (err u107))
(define-constant err-invalid-status (err u108))

;; Data Variables
(define-data-var artwork-count uint u0)
(define-data-var maintenance-count uint u0)
(define-data-var contract-count uint u0)
(define-data-var assessment-count uint u0)
(define-data-var restoration-count uint u0)
(define-data-var total-maintenance-cost uint u0)
(define-data-var total-commission-paid uint u0)

;; Status constants
(define-constant status-active u1)
(define-constant status-maintenance-needed u2)
(define-constant status-under-restoration u3)
(define-constant status-good-condition u4)
(define-constant status-poor-condition u5)

;; Data Maps

;; Artwork registry
(define-map artworks
  { artwork-id: uint }
  {
    title: (string-ascii 200),
    artist: principal,
    creation-date: uint,
    installation-date: uint,
    location: (string-ascii 200),
    materials: (string-ascii 200),
    dimensions: (string-ascii 100),
    status: uint,
    registered-by: principal,
    registration-block: uint,
    last-maintenance: (optional uint),
    last-assessment: (optional uint)
  }
)

;; Maintenance schedule and records
(define-map maintenance-records
  { maintenance-id: uint }
  {
    artwork-id: uint,
    scheduled-date: uint,
    completed-date: (optional uint),
    maintenance-type: (string-ascii 100),
    description: (string-ascii 500),
    cost: uint,
    provider: principal,
    completed: bool,
    scheduled-by: principal
  }
)

;; Artist contracts
(define-map artist-contracts
  { contract-id: uint }
  {
    artwork-id: uint,
    artist: principal,
    commission-amount: uint,
    paid-amount: uint,
    payment-schedule: (string-ascii 200),
    contract-terms: (string-ascii 500),
    start-date: uint,
    end-date: (optional uint),
    completed: bool,
    created-by: principal
  }
)

;; Condition assessments
(define-map condition-assessments
  { assessment-id: uint }
  {
    artwork-id: uint,
    assessor: principal,
    assessment-date: uint,
    condition-rating: uint,
    findings: (string-ascii 500),
    recommendations: (string-ascii 500),
    urgency-level: uint,
    photos-hash: (string-ascii 100),
    recorded-by: principal
  }
)

;; Restoration activities
(define-map restoration-records
  { restoration-id: uint }
  {
    artwork-id: uint,
    start-date: uint,
    end-date: (optional uint),
    restoration-type: (string-ascii 100),
    materials-used: (string-ascii 300),
    techniques: (string-ascii 300),
    cost: uint,
    conservator: principal,
    completed: bool,
    before-photos: (string-ascii 100),
    after-photos: (optional (string-ascii 100)),
    initiated-by: principal
  }
)

;; Artwork lookup by title
(define-map artwork-lookup
  { title: (string-ascii 200) }
  { artwork-id: uint }
)

;; Artist artwork mapping
(define-map artist-artworks
  { artist: principal, index: uint }
  { artwork-id: uint }
)

;; Artist artwork count
(define-map artist-artwork-count
  { artist: principal }
  { count: uint }
)

;; Public Functions

;; Register a new artwork
(define-public (register-artwork (title (string-ascii 200)) (artist principal) (creation-date uint)
                                 (location (string-ascii 200)) (materials (string-ascii 200)) (dimensions (string-ascii 100)))
  (let
    (
      (new-artwork-id (+ (var-get artwork-count) u1))
      (artist-count (default-to u0 (get count (map-get? artist-artwork-count { artist: artist }))))
    )
    (asserts! (is-none (map-get? artwork-lookup { title: title })) err-already-exists)
    (asserts! (> creation-date u0) err-invalid-data)
    (map-set artworks
      { artwork-id: new-artwork-id }
      {
        title: title,
        artist: artist,
        creation-date: creation-date,
        installation-date: block-height,
        location: location,
        materials: materials,
        dimensions: dimensions,
        status: status-active,
        registered-by: tx-sender,
        registration-block: block-height,
        last-maintenance: none,
        last-assessment: none
      }
    )
    (map-set artwork-lookup { title: title } { artwork-id: new-artwork-id })
    (map-set artist-artworks { artist: artist, index: artist-count } { artwork-id: new-artwork-id })
    (map-set artist-artwork-count { artist: artist } { count: (+ artist-count u1) })
    (var-set artwork-count new-artwork-id)
    (ok new-artwork-id)
  )
)

;; Update artwork information
(define-public (update-artwork-info (artwork-id uint) (location (string-ascii 200)) (status uint))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
    )
    (asserts! (is-eq (get registered-by artwork) tx-sender) err-unauthorized)
    (asserts! (<= status u5) err-invalid-status)
    (map-set artworks
      { artwork-id: artwork-id }
      (merge artwork { location: location, status: status })
    )
    (ok true)
  )
)

;; Schedule maintenance
(define-public (schedule-maintenance (artwork-id uint) (scheduled-date uint) (maintenance-type (string-ascii 100))
                                      (description (string-ascii 500)) (provider principal))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
      (new-maintenance-id (+ (var-get maintenance-count) u1))
    )
    (asserts! (>= scheduled-date block-height) err-invalid-data)
    (map-set maintenance-records
      { maintenance-id: new-maintenance-id }
      {
        artwork-id: artwork-id,
        scheduled-date: scheduled-date,
        completed-date: none,
        maintenance-type: maintenance-type,
        description: description,
        cost: u0,
        provider: provider,
        completed: false,
        scheduled-by: tx-sender
      }
    )
    (var-set maintenance-count new-maintenance-id)
    (ok new-maintenance-id)
  )
)

;; Record maintenance activity
(define-public (record-maintenance-activity (maintenance-id uint) (cost uint))
  (let
    (
      (maintenance (unwrap! (map-get? maintenance-records { maintenance-id: maintenance-id }) err-not-found))
      (artwork (unwrap! (map-get? artworks { artwork-id: (get artwork-id maintenance) }) err-not-found))
    )
    (asserts! (is-eq (get provider maintenance) tx-sender) err-unauthorized)
    (asserts! (is-eq (get completed maintenance) false) err-invalid-data)
    (map-set maintenance-records
      { maintenance-id: maintenance-id }
      (merge maintenance { completed: true, completed-date: (some block-height), cost: cost })
    )
    (map-set artworks
      { artwork-id: (get artwork-id maintenance) }
      (merge artwork { last-maintenance: (some block-height), status: status-good-condition })
    )
    (var-set total-maintenance-cost (+ (var-get total-maintenance-cost) cost))
    (ok true)
  )
)

;; Create artist contract
(define-public (create-artist-contract (artwork-id uint) (artist principal) (commission-amount uint)
                                        (payment-schedule (string-ascii 200)) (contract-terms (string-ascii 500)))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
      (new-contract-id (+ (var-get contract-count) u1))
    )
    (asserts! (is-eq (get artist artwork) artist) err-unauthorized)
    (asserts! (> commission-amount u0) err-invalid-data)
    (map-set artist-contracts
      { contract-id: new-contract-id }
      {
        artwork-id: artwork-id,
        artist: artist,
        commission-amount: commission-amount,
        paid-amount: u0,
        payment-schedule: payment-schedule,
        contract-terms: contract-terms,
        start-date: block-height,
        end-date: none,
        completed: false,
        created-by: tx-sender
      }
    )
    (var-set contract-count new-contract-id)
    (ok new-contract-id)
  )
)

;; Process commission payment
(define-public (process-commission-payment (contract-id uint) (payment-amount uint))
  (let
    (
      (contract (unwrap! (map-get? artist-contracts { contract-id: contract-id }) err-not-found))
      (new-paid-amount (+ (get paid-amount contract) payment-amount))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get completed contract) false) err-contract-completed)
    (asserts! (<= new-paid-amount (get commission-amount contract)) err-invalid-data)
    (map-set artist-contracts
      { contract-id: contract-id }
      (merge contract {
        paid-amount: new-paid-amount,
        completed: (is-eq new-paid-amount (get commission-amount contract)),
        end-date: (if (is-eq new-paid-amount (get commission-amount contract)) (some block-height) none)
      })
    )
    (var-set total-commission-paid (+ (var-get total-commission-paid) payment-amount))
    (ok true)
  )
)

;; Submit condition assessment
(define-public (submit-condition-assessment (artwork-id uint) (condition-rating uint) (findings (string-ascii 500))
                                             (recommendations (string-ascii 500)) (urgency-level uint) (photos-hash (string-ascii 100)))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
      (new-assessment-id (+ (var-get assessment-count) u1))
    )
    (asserts! (<= condition-rating u10) err-invalid-data)
    (asserts! (<= urgency-level u10) err-invalid-data)
    (map-set condition-assessments
      { assessment-id: new-assessment-id }
      {
        artwork-id: artwork-id,
        assessor: tx-sender,
        assessment-date: block-height,
        condition-rating: condition-rating,
        findings: findings,
        recommendations: recommendations,
        urgency-level: urgency-level,
        photos-hash: photos-hash,
        recorded-by: tx-sender
      }
    )
    (map-set artworks
      { artwork-id: artwork-id }
      (merge artwork {
        last-assessment: (some block-height),
        status: (if (<= condition-rating u5) status-poor-condition status-good-condition)
      })
    )
    (var-set assessment-count new-assessment-id)
    (ok new-assessment-id)
  )
)

;; Initiate restoration
(define-public (initiate-restoration (artwork-id uint) (restoration-type (string-ascii 100)) (conservator principal))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
      (new-restoration-id (+ (var-get restoration-count) u1))
    )
    (asserts! (not (is-eq (get status artwork) status-under-restoration)) err-restoration-active)
    (map-set restoration-records
      { restoration-id: new-restoration-id }
      {
        artwork-id: artwork-id,
        start-date: block-height,
        end-date: none,
        restoration-type: restoration-type,
        materials-used: "",
        techniques: "",
        cost: u0,
        conservator: conservator,
        completed: false,
        before-photos: "",
        after-photos: none,
        initiated-by: tx-sender
      }
    )
    (map-set artworks
      { artwork-id: artwork-id }
      (merge artwork { status: status-under-restoration })
    )
    (var-set restoration-count new-restoration-id)
    (ok new-restoration-id)
  )
)

;; Document restoration activity
(define-public (document-restoration-activity (restoration-id uint) (materials-used (string-ascii 300))
                                               (techniques (string-ascii 300)) (cost uint) (after-photos (string-ascii 100)))
  (let
    (
      (restoration (unwrap! (map-get? restoration-records { restoration-id: restoration-id }) err-not-found))
      (artwork (unwrap! (map-get? artworks { artwork-id: (get artwork-id restoration) }) err-not-found))
    )
    (asserts! (is-eq (get conservator restoration) tx-sender) err-unauthorized)
    (asserts! (is-eq (get completed restoration) false) err-invalid-data)
    (map-set restoration-records
      { restoration-id: restoration-id }
      (merge restoration {
        materials-used: materials-used,
        techniques: techniques,
        cost: cost,
        after-photos: (some after-photos),
        completed: true,
        end-date: (some block-height)
      })
    )
    (map-set artworks
      { artwork-id: (get artwork-id restoration) }
      (merge artwork { status: status-good-condition })
    )
    (ok true)
  )
)

;; Update artwork status
(define-public (update-artwork-status (artwork-id uint) (new-status uint))
  (let
    (
      (artwork (unwrap! (map-get? artworks { artwork-id: artwork-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-status u5) err-invalid-status)
    (map-set artworks
      { artwork-id: artwork-id }
      (merge artwork { status: new-status })
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get artwork information
(define-read-only (get-artwork-info (artwork-id uint))
  (map-get? artworks { artwork-id: artwork-id })
)

;; Get maintenance record
(define-read-only (get-maintenance-record (maintenance-id uint))
  (map-get? maintenance-records { maintenance-id: maintenance-id })
)

;; Get artist contract
(define-read-only (get-artist-contract (contract-id uint))
  (map-get? artist-contracts { contract-id: contract-id })
)

;; Get condition assessment
(define-read-only (get-condition-assessment (assessment-id uint))
  (map-get? condition-assessments { assessment-id: assessment-id })
)

;; Get restoration record
(define-read-only (get-restoration-record (restoration-id uint))
  (map-get? restoration-records { restoration-id: restoration-id })
)

;; Get artwork ID by title
(define-read-only (get-artwork-id-by-title (title (string-ascii 200)))
  (map-get? artwork-lookup { title: title })
)

;; Get artist artwork by index
(define-read-only (get-artist-artwork (artist principal) (index uint))
  (map-get? artist-artworks { artist: artist, index: index })
)

;; Get artist artwork count
(define-read-only (get-artist-artwork-count (artist principal))
  (default-to u0 (get count (map-get? artist-artwork-count { artist: artist })))
)

;; Calculate total maintenance costs for artwork
(define-read-only (calculate-artwork-maintenance-cost (artwork-id uint))
  (ok u0) ;; Simplified - would iterate through maintenance records
)

;; Get total counts
(define-read-only (get-artwork-count)
  (ok (var-get artwork-count))
)

(define-read-only (get-maintenance-count)
  (ok (var-get maintenance-count))
)

(define-read-only (get-contract-count)
  (ok (var-get contract-count))
)

(define-read-only (get-assessment-count)
  (ok (var-get assessment-count))
)

(define-read-only (get-restoration-count)
  (ok (var-get restoration-count))
)

(define-read-only (get-total-maintenance-cost)
  (ok (var-get total-maintenance-cost))
)

(define-read-only (get-total-commission-paid)
  (ok (var-get total-commission-paid))
)


;; title: art-registry-coordinator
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

