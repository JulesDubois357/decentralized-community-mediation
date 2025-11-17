;; Community Mediation Coordinator Smart Contract
;; Manages mediator training, case intake, session scheduling, and resolution tracking

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-not-certified (err u105))
(define-constant err-not-available (err u106))
(define-constant err-invalid-input (err u107))

;; Data Variables
(define-data-var mediator-id-nonce uint u0)
(define-data-var case-id-nonce uint u0)
(define-data-var session-id-nonce uint u0)
(define-data-var resolution-id-nonce uint u0)

;; Mediator certification levels
(define-constant cert-level-trainee u1)
(define-constant cert-level-certified u2)
(define-constant cert-level-senior u3)
(define-constant cert-level-master u4)

;; Case status types
(define-constant status-intake u1)
(define-constant status-assigned u2)
(define-constant status-in-mediation u3)
(define-constant status-resolved u4)
(define-constant status-closed u5)

;; Data Maps

;; Mediator registry with training and certification tracking
(define-map mediators
    { mediator-id: uint }
    {
        mediator-address: principal,
        certification-level: uint,
        training-hours: uint,
        cases-handled: uint,
        success-rate: uint,
        available: bool,
        specializations: (string-ascii 200),
        registered-at: uint
    }
)

;; Mediator availability schedule
(define-map mediator-availability
    { mediator-id: uint, date: uint }
    { available-slots: uint, booked-slots: uint }
)

;; Mediation cases registry
(define-map mediation-cases
    { case-id: uint }
    {
        parties: (list 5 principal),
        case-type: (string-ascii 100),
        description: (string-ascii 500),
        status: uint,
        assigned-mediator: (optional uint),
        priority: uint,
        created-at: uint,
        updated-at: uint
    }
)

;; Mediation sessions
(define-map mediation-sessions
    { session-id: uint }
    {
        case-id: uint,
        mediator-id: uint,
        session-date: uint,
        duration: uint,
        notes: (string-ascii 500),
        outcome: (string-ascii 200),
        completed: bool
    }
)

;; Resolution records
(define-map resolutions
    { resolution-id: uint }
    {
        case-id: uint,
        agreement-terms: (string-ascii 1000),
        parties-agreed: (list 5 principal),
        follow-up-required: bool,
        follow-up-date: (optional uint),
        resolution-date: uint,
        compliance-status: (string-ascii 50)
    }
)

;; Conflict prevention programs
(define-map prevention-programs
    { program-id: uint }
    {
        program-name: (string-ascii 100),
        description: (string-ascii 500),
        coordinator: principal,
        participants: uint,
        active: bool
    }
)

;; Mediator lookup by address
(define-map mediator-address-to-id
    { mediator-address: principal }
    { mediator-id: uint }
)

;; Read-only functions

(define-read-only (get-mediator (mediator-id uint))
    (map-get? mediators { mediator-id: mediator-id })
)

(define-read-only (get-mediator-by-address (mediator-address principal))
    (match (map-get? mediator-address-to-id { mediator-address: mediator-address })
        entry (map-get? mediators { mediator-id: (get mediator-id entry) })
        none
    )
)

(define-read-only (get-case (case-id uint))
    (map-get? mediation-cases { case-id: case-id })
)

(define-read-only (get-session (session-id uint))
    (map-get? mediation-sessions { session-id: session-id })
)

(define-read-only (get-resolution (resolution-id uint))
    (map-get? resolutions { resolution-id: resolution-id })
)

(define-read-only (get-mediator-availability (mediator-id uint) (date uint))
    (map-get? mediator-availability { mediator-id: mediator-id, date: date })
)

(define-read-only (is-mediator-certified (mediator-id uint))
    (match (map-get? mediators { mediator-id: mediator-id })
        mediator (>= (get certification-level mediator) cert-level-certified)
        false
    )
)

(define-read-only (get-current-mediator-nonce)
    (var-get mediator-id-nonce)
)

(define-read-only (get-current-case-nonce)
    (var-get case-id-nonce)
)

;; Public functions

;; Register new mediator
(define-public (register-mediator (specializations (string-ascii 200)))
    (let
        (
            (new-mediator-id (+ (var-get mediator-id-nonce) u1))
        )
        (asserts! (is-none (map-get? mediator-address-to-id { mediator-address: tx-sender })) err-already-exists)
        
        (map-set mediators
            { mediator-id: new-mediator-id }
            {
                mediator-address: tx-sender,
                certification-level: cert-level-trainee,
                training-hours: u0,
                cases-handled: u0,
                success-rate: u0,
                available: true,
                specializations: specializations,
                registered-at: stacks-block-height
            }
        )
        
        (map-set mediator-address-to-id
            { mediator-address: tx-sender }
            { mediator-id: new-mediator-id }
        )
        
        (var-set mediator-id-nonce new-mediator-id)
        (ok new-mediator-id)
    )
)

;; Update mediator training hours
(define-public (update-training-hours (mediator-id uint) (hours uint))
    (let
        (
            (mediator (unwrap! (map-get? mediators { mediator-id: mediator-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set mediators
            { mediator-id: mediator-id }
            (merge mediator { training-hours: (+ (get training-hours mediator) hours) })
        )
        (ok true)
    )
)

;; Update mediator certification level
(define-public (update-certification (mediator-id uint) (new-level uint))
    (let
        (
            (mediator (unwrap! (map-get? mediators { mediator-id: mediator-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-level cert-level-master) err-invalid-input)
        
        (map-set mediators
            { mediator-id: mediator-id }
            (merge mediator { certification-level: new-level })
        )
        (ok true)
    )
)

;; Set mediator availability
(define-public (set-availability (mediator-id uint) (available bool))
    (let
        (
            (mediator (unwrap! (map-get? mediators { mediator-id: mediator-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get mediator-address mediator)) err-unauthorized)
        
        (map-set mediators
            { mediator-id: mediator-id }
            (merge mediator { available: available })
        )
        (ok true)
    )
)

;; Set availability schedule for specific date
(define-public (set-availability-schedule (mediator-id uint) (date uint) (slots uint))
    (let
        (
            (mediator (unwrap! (map-get? mediators { mediator-id: mediator-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get mediator-address mediator)) err-unauthorized)
        
        (map-set mediator-availability
            { mediator-id: mediator-id, date: date }
            { available-slots: slots, booked-slots: u0 }
        )
        (ok true)
    )
)

;; Create new mediation case
(define-public (create-case 
    (parties (list 5 principal))
    (case-type (string-ascii 100))
    (description (string-ascii 500))
    (priority uint))
    (let
        (
            (new-case-id (+ (var-get case-id-nonce) u1))
        )
        (asserts! (> (len parties) u0) err-invalid-input)
        
        (map-set mediation-cases
            { case-id: new-case-id }
            {
                parties: parties,
                case-type: case-type,
                description: description,
                status: status-intake,
                assigned-mediator: none,
                priority: priority,
                created-at: stacks-block-height,
                updated-at: stacks-block-height
            }
        )
        
        (var-set case-id-nonce new-case-id)
        (ok new-case-id)
    )
)

;; Assign mediator to case
(define-public (assign-mediator (case-id uint) (mediator-id uint))
    (let
        (
            (case-data (unwrap! (map-get? mediation-cases { case-id: case-id }) err-not-found))
            (mediator (unwrap! (map-get? mediators { mediator-id: mediator-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (>= (get certification-level mediator) cert-level-certified) err-not-certified)
        (asserts! (get available mediator) err-not-available)
        
        (map-set mediation-cases
            { case-id: case-id }
            (merge case-data { 
                assigned-mediator: (some mediator-id),
                status: status-assigned,
                updated-at: stacks-block-height
            })
        )
        (ok true)
    )
)

;; Update case status
(define-public (update-case-status (case-id uint) (new-status uint))
    (let
        (
            (case-data (unwrap! (map-get? mediation-cases { case-id: case-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-status status-closed) err-invalid-status)
        
        (map-set mediation-cases
            { case-id: case-id }
            (merge case-data { 
                status: new-status,
                updated-at: stacks-block-height
            })
        )
        (ok true)
    )
)

;; Create mediation session
(define-public (create-session
    (case-id uint)
    (mediator-id uint)
    (session-date uint)
    (duration uint))
    (let
        (
            (new-session-id (+ (var-get session-id-nonce) u1))
            (case-data (unwrap! (map-get? mediation-cases { case-id: case-id }) err-not-found))
            (mediator (unwrap! (map-get? mediators { mediator-id: mediator-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get mediator-address mediator)) err-unauthorized)
        
        (map-set mediation-sessions
            { session-id: new-session-id }
            {
                case-id: case-id,
                mediator-id: mediator-id,
                session-date: session-date,
                duration: duration,
                notes: "",
                outcome: "",
                completed: false
            }
        )
        
        (var-set session-id-nonce new-session-id)
        (ok new-session-id)
    )
)

;; Complete mediation session
(define-public (complete-session
    (session-id uint)
    (notes (string-ascii 500))
    (outcome (string-ascii 200)))
    (let
        (
            (session (unwrap! (map-get? mediation-sessions { session-id: session-id }) err-not-found))
            (mediator (unwrap! (map-get? mediators { mediator-id: (get mediator-id session) }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get mediator-address mediator)) err-unauthorized)
        
        (map-set mediation-sessions
            { session-id: session-id }
            (merge session {
                notes: notes,
                outcome: outcome,
                completed: true
            })
        )
        (ok true)
    )
)

;; Record resolution
(define-public (record-resolution
    (case-id uint)
    (agreement-terms (string-ascii 1000))
    (parties-agreed (list 5 principal))
    (follow-up-required bool)
    (follow-up-date (optional uint)))
    (let
        (
            (new-resolution-id (+ (var-get resolution-id-nonce) u1))
            (case-data (unwrap! (map-get? mediation-cases { case-id: case-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set resolutions
            { resolution-id: new-resolution-id }
            {
                case-id: case-id,
                agreement-terms: agreement-terms,
                parties-agreed: parties-agreed,
                follow-up-required: follow-up-required,
                follow-up-date: follow-up-date,
                resolution-date: stacks-block-height,
                compliance-status: "pending"
            }
        )
        
        (var-set resolution-id-nonce new-resolution-id)
        (try! (update-case-status case-id status-resolved))
        (ok new-resolution-id)
    )
)

;; Update compliance status
(define-public (update-compliance-status
    (resolution-id uint)
    (status (string-ascii 50)))
    (let
        (
            (resolution (unwrap! (map-get? resolutions { resolution-id: resolution-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set resolutions
            { resolution-id: resolution-id }
            (merge resolution { compliance-status: status })
        )
        (ok true)
    )
)

;; Create conflict prevention program
(define-public (create-prevention-program
    (program-id uint)
    (program-name (string-ascii 100))
    (description (string-ascii 500)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set prevention-programs
            { program-id: program-id }
            {
                program-name: program-name,
                description: description,
                coordinator: tx-sender,
                participants: u0,
                active: true
            }
        )
        (ok true)
    )
)

