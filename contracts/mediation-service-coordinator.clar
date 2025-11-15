;; Mediation Service Coordinator Contract
;; Manages mediator certification, case assignment, session coordination, and conflict resolution tracking

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-not-certified (err u105))
(define-constant err-case-closed (err u106))

;; Case status
(define-constant status-open u1)
(define-constant status-assigned u2)
(define-constant status-in-progress u3)
(define-constant status-resolved u4)
(define-constant status-closed u5)

;; Resolution outcomes
(define-constant outcome-agreement-reached u1)
(define-constant outcome-partial-agreement u2)
(define-constant outcome-no-agreement u3)
(define-constant outcome-withdrawn u4)

;; Data Variables
(define-data-var mediator-counter uint u0)
(define-data-var case-counter uint u0)
(define-data-var session-counter uint u0)
(define-data-var resource-counter uint u0)
(define-data-var workshop-counter uint u0)

;; Data Maps

;; Mediator registry with certification tracking
(define-map mediators
  { mediator-id: uint }
  {
    owner: principal,
    certification-type: (string-ascii 50),
    specializations: (string-ascii 200),
    years-experience: uint,
    registered-at: uint,
    is-certified: bool,
    is-active: bool,
    total-cases: uint,
    successful-resolutions: uint,
    rating: uint
  }
)

;; Conflict case registry
(define-map cases
  { case-id: uint }
  {
    filed-by: principal,
    conflict-type: (string-ascii 50),
    description: (string-ascii 200),
    status: uint,
    priority: uint,
    filed-at: uint,
    assigned-mediator: uint,
    resolution-outcome: uint,
    closed-at: uint
  }
)

;; Mediation sessions
(define-map sessions
  { session-id: uint }
  {
    case-id: uint,
    mediator-id: uint,
    session-date: uint,
    duration: uint,
    notes: (string-ascii 200),
    progress-rating: uint,
    completed: bool
  }
)

;; Resolution agreements
(define-map agreements
  { case-id: uint }
  {
    terms: (string-ascii 200),
    agreed-by-parties: bool,
    signed-at: uint,
    compliance-status: uint,
    follow-up-date: uint
  }
)

;; Education resources
(define-map resources
  { resource-id: uint }
  {
    title: (string-ascii 100),
    category: (string-ascii 50),
    description: (string-ascii 200),
    contributed-by: principal,
    access-count: uint,
    created-at: uint
  }
)

;; Prevention workshops
(define-map workshops
  { workshop-id: uint }
  {
    title: (string-ascii 100),
    topic: (string-ascii 50),
    facilitator: principal,
    date: uint,
    participant-count: uint,
    max-participants: uint,
    is-active: bool
  }
)

;; Principal to mediator mapping
(define-map principal-to-mediator
  { owner: principal }
  { mediator-id: uint }
)

;; Read-only functions

(define-read-only (get-mediator (mediator-id uint))
  (map-get? mediators { mediator-id: mediator-id })
)

(define-read-only (get-case (case-id uint))
  (map-get? cases { case-id: case-id })
)

(define-read-only (get-session (session-id uint))
  (map-get? sessions { session-id: session-id })
)

(define-read-only (get-agreement (case-id uint))
  (map-get? agreements { case-id: case-id })
)

(define-read-only (get-resource (resource-id uint))
  (map-get? resources { resource-id: resource-id })
)

(define-read-only (get-workshop (workshop-id uint))
  (map-get? workshops { workshop-id: workshop-id })
)

(define-read-only (get-mediator-by-principal (owner principal))
  (match (map-get? principal-to-mediator { owner: owner })
    mapping (map-get? mediators { mediator-id: (get mediator-id mapping) })
    none
  )
)

(define-read-only (get-mediator-success-rate (mediator-id uint))
  (match (map-get? mediators { mediator-id: mediator-id })
    mediator 
      (if (> (get total-cases mediator) u0)
        (ok (/ (* (get successful-resolutions mediator) u100) (get total-cases mediator)))
        (ok u0)
      )
    err-not-found
  )
)

;; Public functions

;; Register as mediator
(define-public (register-mediator (certification-type (string-ascii 50)) (specializations (string-ascii 200)) (years-experience uint))
  (let
    (
      (new-mediator-id (+ (var-get mediator-counter) u1))
    )
    (asserts! (is-none (map-get? principal-to-mediator { owner: tx-sender })) err-already-exists)
    
    (map-set mediators
      { mediator-id: new-mediator-id }
      {
        owner: tx-sender,
        certification-type: certification-type,
        specializations: specializations,
        years-experience: years-experience,
        registered-at: stacks-block-height,
        is-certified: false,
        is-active: true,
        total-cases: u0,
        successful-resolutions: u0,
        rating: u0
      }
    )
    
    (map-set principal-to-mediator
      { owner: tx-sender }
      { mediator-id: new-mediator-id }
    )
    
    (var-set mediator-counter new-mediator-id)
    (ok new-mediator-id)
  )
)

;; File a conflict case
(define-public (file-case (conflict-type (string-ascii 50)) (description (string-ascii 200)) (priority uint))
  (let
    (
      (new-case-id (+ (var-get case-counter) u1))
    )
    (map-set cases
      { case-id: new-case-id }
      {
        filed-by: tx-sender,
        conflict-type: conflict-type,
        description: description,
        status: status-open,
        priority: priority,
        filed-at: stacks-block-height,
        assigned-mediator: u0,
        resolution-outcome: u0,
        closed-at: u0
      }
    )
    
    (var-set case-counter new-case-id)
    (ok new-case-id)
  )
)

;; Assign mediator to case (owner only)
(define-public (assign-mediator (case-id uint) (mediator-id uint))
  (let
    (
      (case-data (unwrap! (map-get? cases { case-id: case-id }) err-not-found))
      (mediator (unwrap! (map-get? mediators { mediator-id: mediator-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get is-certified mediator) err-not-certified)
    (asserts! (is-eq (get status case-data) status-open) err-invalid-status)
    
    (map-set cases
      { case-id: case-id }
      (merge case-data {
        assigned-mediator: mediator-id,
        status: status-assigned
      })
    )
    
    (ok true)
  )
)

;; Accept case assignment (mediator only)
(define-public (accept-case (case-id uint))
  (let
    (
      (case-data (unwrap! (map-get? cases { case-id: case-id }) err-not-found))
      (mediator-mapping (unwrap! (map-get? principal-to-mediator { owner: tx-sender }) err-not-found))
      (mediator (unwrap! (map-get? mediators { mediator-id: (get mediator-id mediator-mapping) }) err-not-found))
    )
    (asserts! (is-eq (get assigned-mediator case-data) (get mediator-id mediator-mapping)) err-unauthorized)
    (asserts! (is-eq (get status case-data) status-assigned) err-invalid-status)
    
    (map-set cases
      { case-id: case-id }
      (merge case-data { status: status-in-progress })
    )
    
    (map-set mediators
      { mediator-id: (get mediator-id mediator-mapping) }
      (merge mediator { total-cases: (+ (get total-cases mediator) u1) })
    )
    
    (ok true)
  )
)

;; Record mediation session
(define-public (record-session (case-id uint) (duration uint) (notes (string-ascii 200)) (progress-rating uint))
  (let
    (
      (case-data (unwrap! (map-get? cases { case-id: case-id }) err-not-found))
      (mediator-mapping (unwrap! (map-get? principal-to-mediator { owner: tx-sender }) err-not-found))
      (new-session-id (+ (var-get session-counter) u1))
    )
    (asserts! (is-eq (get assigned-mediator case-data) (get mediator-id mediator-mapping)) err-unauthorized)
    (asserts! (is-eq (get status case-data) status-in-progress) err-invalid-status)
    
    (map-set sessions
      { session-id: new-session-id }
      {
        case-id: case-id,
        mediator-id: (get mediator-id mediator-mapping),
        session-date: stacks-block-height,
        duration: duration,
        notes: notes,
        progress-rating: progress-rating,
        completed: true
      }
    )
    
    (var-set session-counter new-session-id)
    (ok new-session-id)
  )
)

;; Create resolution agreement
(define-public (create-agreement (case-id uint) (terms (string-ascii 200)) (follow-up-date uint))
  (let
    (
      (case-data (unwrap! (map-get? cases { case-id: case-id }) err-not-found))
      (mediator-mapping (unwrap! (map-get? principal-to-mediator { owner: tx-sender }) err-not-found))
    )
    (asserts! (is-eq (get assigned-mediator case-data) (get mediator-id mediator-mapping)) err-unauthorized)
    (asserts! (is-eq (get status case-data) status-in-progress) err-invalid-status)
    
    (map-set agreements
      { case-id: case-id }
      {
        terms: terms,
        agreed-by-parties: false,
        signed-at: u0,
        compliance-status: u0,
        follow-up-date: follow-up-date
      }
    )
    
    (ok true)
  )
)

;; Sign agreement (parties)
(define-public (sign-agreement (case-id uint))
  (let
    (
      (case-data (unwrap! (map-get? cases { case-id: case-id }) err-not-found))
      (agreement (unwrap! (map-get? agreements { case-id: case-id }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender (get filed-by case-data)) (is-eq tx-sender contract-owner)) err-unauthorized)
    
    (map-set agreements
      { case-id: case-id }
      (merge agreement {
        agreed-by-parties: true,
        signed-at: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; Resolve case
(define-public (resolve-case (case-id uint) (outcome uint))
  (let
    (
      (case-data (unwrap! (map-get? cases { case-id: case-id }) err-not-found))
      (mediator-mapping (unwrap! (map-get? principal-to-mediator { owner: tx-sender }) err-not-found))
      (mediator (unwrap! (map-get? mediators { mediator-id: (get mediator-id mediator-mapping) }) err-not-found))
    )
    (asserts! (is-eq (get assigned-mediator case-data) (get mediator-id mediator-mapping)) err-unauthorized)
    (asserts! (is-eq (get status case-data) status-in-progress) err-invalid-status)
    
    (map-set cases
      { case-id: case-id }
      (merge case-data {
        status: status-resolved,
        resolution-outcome: outcome,
        closed-at: stacks-block-height
      })
    )
    
    ;; Update mediator stats if successful
    (if (is-eq outcome outcome-agreement-reached)
      (map-set mediators
        { mediator-id: (get mediator-id mediator-mapping) }
        (merge mediator { successful-resolutions: (+ (get successful-resolutions mediator) u1) })
      )
      true
    )
    
    (ok true)
  )
)

;; Add education resource
(define-public (add-resource (title (string-ascii 100)) (category (string-ascii 50)) (description (string-ascii 200)))
  (let
    (
      (new-resource-id (+ (var-get resource-counter) u1))
    )
    (map-set resources
      { resource-id: new-resource-id }
      {
        title: title,
        category: category,
        description: description,
        contributed-by: tx-sender,
        access-count: u0,
        created-at: stacks-block-height
      }
    )
    
    (var-set resource-counter new-resource-id)
    (ok new-resource-id)
  )
)

;; Create prevention workshop
(define-public (create-workshop (title (string-ascii 100)) (topic (string-ascii 50)) (date uint) (max-participants uint))
  (let
    (
      (new-workshop-id (+ (var-get workshop-counter) u1))
    )
    (map-set workshops
      { workshop-id: new-workshop-id }
      {
        title: title,
        topic: topic,
        facilitator: tx-sender,
        date: date,
        participant-count: u0,
        max-participants: max-participants,
        is-active: true
      }
    )
    
    (var-set workshop-counter new-workshop-id)
    (ok new-workshop-id)
  )
)

;; Certify mediator (owner only)
(define-public (certify-mediator (mediator-id uint))
  (let
    (
      (mediator (unwrap! (map-get? mediators { mediator-id: mediator-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set mediators
      { mediator-id: mediator-id }
      (merge mediator { is-certified: true })
    )
    (ok true)
  )
)

