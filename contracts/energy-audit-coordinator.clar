;; Energy Audit Coordinator
;; Manages home energy assessments, improvement recommendations, contractor matching,
;; and project tracking for residential energy efficiency

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-data (err u103))
(define-constant err-not-auditor (err u104))
(define-constant err-not-contractor (err u105))
(define-constant err-audit-completed (err u106))
(define-constant err-project-exists (err u107))

;; Status constants
(define-constant status-scheduled u1)
(define-constant status-completed u2)
(define-constant status-recommendations-generated u3)
(define-constant project-status-proposed u1)
(define-constant project-status-in-progress u2)
(define-constant project-status-completed u3)

;; Data Variables
(define-data-var auditor-nonce uint u0)
(define-data-var audit-nonce uint u0)
(define-data-var recommendation-nonce uint u0)
(define-data-var contractor-nonce uint u0)
(define-data-var project-nonce uint u0)

;; Data Maps

;; Auditor Registry
(define-map auditors
  { auditor-id: uint }
  {
    auditor: principal,
    name: (string-ascii 100),
    certification: (string-ascii 100),
    specialization: (string-ascii 100),
    is-active: bool,
    audits-completed: uint,
    registered-at: uint
  }
)

;; Homeowner Properties
(define-map properties
  { homeowner: principal }
  {
    address: (string-ascii 200),
    property-type: (string-ascii 50),
    square-footage: uint,
    year-built: uint,
    registered-at: uint
  }
)

;; Audit Schedules
(define-map audits
  { audit-id: uint }
  {
    homeowner: principal,
    auditor-id: uint,
    scheduled-date: uint,
    status: uint,
    baseline-energy-usage: uint,
    findings: (string-ascii 500),
    completed-at: (optional uint),
    created-at: uint
  }
)

;; Improvement Recommendations
(define-map recommendations
  { recommendation-id: uint }
  {
    audit-id: uint,
    homeowner: principal,
    improvement-type: (string-ascii 100),
    description: (string-ascii 300),
    estimated-cost: uint,
    expected-savings: uint,
    priority: uint,
    created-by: principal,
    created-at: uint
  }
)

;; Contractor Registry
(define-map contractors
  { contractor-id: uint }
  {
    contractor: principal,
    name: (string-ascii 100),
    specialization: (string-ascii 100),
    license-number: (string-ascii 50),
    is-active: bool,
    projects-completed: uint,
    registered-at: uint
  }
)

;; Improvement Projects
(define-map projects
  { project-id: uint }
  {
    homeowner: principal,
    contractor-id: uint,
    recommendation-id: uint,
    project-description: (string-ascii 300),
    agreed-cost: uint,
    status: uint,
    started-at: (optional uint),
    completed-at: (optional uint),
    energy-savings-achieved: uint,
    created-at: uint
  }
)

;; Auditor Authorization
(define-map auditor-principals
  { auditor: principal }
  { auditor-id: uint, authorized: bool }
)

;; Contractor Authorization
(define-map contractor-principals
  { contractor: principal }
  { contractor-id: uint, authorized: bool }
)

;; Public Functions

;; Register as an auditor
(define-public (register-auditor
  (name (string-ascii 100))
  (certification (string-ascii 100))
  (specialization (string-ascii 100)))
  (let
    ((auditor-id (+ (var-get auditor-nonce) u1)))
    (asserts! (is-none (map-get? auditor-principals { auditor: tx-sender })) err-unauthorized)
    (map-set auditors
      { auditor-id: auditor-id }
      {
        auditor: tx-sender,
        name: name,
        certification: certification,
        specialization: specialization,
        is-active: true,
        audits-completed: u0,
        registered-at: block-height
      }
    )
    (map-set auditor-principals
      { auditor: tx-sender }
      { auditor-id: auditor-id, authorized: true }
    )
    (var-set auditor-nonce auditor-id)
    (ok auditor-id)
  )
)

;; Register property
(define-public (register-property
  (address (string-ascii 200))
  (property-type (string-ascii 50))
  (square-footage uint)
  (year-built uint))
  (begin
    (map-set properties
      { homeowner: tx-sender }
      {
        address: address,
        property-type: property-type,
        square-footage: square-footage,
        year-built: year-built,
        registered-at: block-height
      }
    )
    (ok true)
  )
)

;; Schedule an audit
(define-public (schedule-audit
  (auditor-id uint)
  (scheduled-date uint))
  (let
    ((audit-id (+ (var-get audit-nonce) u1))
     (auditor (unwrap! (map-get? auditors { auditor-id: auditor-id }) err-not-found)))
    (asserts! (is-some (map-get? properties { homeowner: tx-sender })) err-not-found)
    (asserts! (get is-active auditor) err-not-auditor)
    (map-set audits
      { audit-id: audit-id }
      {
        homeowner: tx-sender,
        auditor-id: auditor-id,
        scheduled-date: scheduled-date,
        status: status-scheduled,
        baseline-energy-usage: u0,
        findings: "",
        completed-at: none,
        created-at: block-height
      }
    )
    (var-set audit-nonce audit-id)
    (ok audit-id)
  )
)

;; Complete audit (auditor only)
(define-public (complete-audit
  (audit-id uint)
  (baseline-usage uint)
  (findings (string-ascii 500)))
  (let
    (
      (audit (unwrap! (map-get? audits { audit-id: audit-id }) err-not-found))
      (auditor-auth (unwrap! (map-get? auditor-principals { auditor: tx-sender }) err-not-auditor))
      (auditor (unwrap! (map-get? auditors { auditor-id: (get auditor-id auditor-auth) }) err-not-found))
    )
    (asserts! (is-eq (get auditor-id audit) (get auditor-id auditor-auth)) err-unauthorized)
    (asserts! (is-eq (get status audit) status-scheduled) err-audit-completed)
    
    (map-set audits
      { audit-id: audit-id }
      (merge audit {
        status: status-completed,
        baseline-energy-usage: baseline-usage,
        findings: findings,
        completed-at: (some block-height)
      })
    )
    
    (map-set auditors
      { auditor-id: (get auditor-id auditor-auth) }
      (merge auditor { audits-completed: (+ (get audits-completed auditor) u1) })
    )
    
    (ok true)
  )
)

;; Create improvement recommendation
(define-public (create-recommendation
  (audit-id uint)
  (improvement-type (string-ascii 100))
  (description (string-ascii 300))
  (estimated-cost uint)
  (expected-savings uint)
  (priority uint))
  (let
    (
      (recommendation-id (+ (var-get recommendation-nonce) u1))
      (audit (unwrap! (map-get? audits { audit-id: audit-id }) err-not-found))
      (auditor-auth (unwrap! (map-get? auditor-principals { auditor: tx-sender }) err-not-auditor))
    )
    (asserts! (is-eq (get auditor-id audit) (get auditor-id auditor-auth)) err-unauthorized)
    (asserts! (is-eq (get status audit) status-completed) err-invalid-data)
    
    (map-set recommendations
      { recommendation-id: recommendation-id }
      {
        audit-id: audit-id,
        homeowner: (get homeowner audit),
        improvement-type: improvement-type,
        description: description,
        estimated-cost: estimated-cost,
        expected-savings: expected-savings,
        priority: priority,
        created-by: tx-sender,
        created-at: block-height
      }
    )
    
    (var-set recommendation-nonce recommendation-id)
    (ok recommendation-id)
  )
)

;; Register as contractor
(define-public (register-contractor
  (name (string-ascii 100))
  (specialization (string-ascii 100))
  (license-number (string-ascii 50)))
  (let
    ((contractor-id (+ (var-get contractor-nonce) u1)))
    (asserts! (is-none (map-get? contractor-principals { contractor: tx-sender })) err-unauthorized)
    (map-set contractors
      { contractor-id: contractor-id }
      {
        contractor: tx-sender,
        name: name,
        specialization: specialization,
        license-number: license-number,
        is-active: true,
        projects-completed: u0,
        registered-at: block-height
      }
    )
    (map-set contractor-principals
      { contractor: tx-sender }
      { contractor-id: contractor-id, authorized: true }
    )
    (var-set contractor-nonce contractor-id)
    (ok contractor-id)
  )
)

;; Create improvement project
(define-public (create-project
  (contractor-id uint)
  (recommendation-id uint)
  (project-description (string-ascii 300))
  (agreed-cost uint))
  (let
    (
      (project-id (+ (var-get project-nonce) u1))
      (recommendation (unwrap! (map-get? recommendations { recommendation-id: recommendation-id }) err-not-found))
      (contractor (unwrap! (map-get? contractors { contractor-id: contractor-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get homeowner recommendation)) err-unauthorized)
    (asserts! (get is-active contractor) err-not-contractor)
    
    (map-set projects
      { project-id: project-id }
      {
        homeowner: tx-sender,
        contractor-id: contractor-id,
        recommendation-id: recommendation-id,
        project-description: project-description,
        agreed-cost: agreed-cost,
        status: project-status-proposed,
        started-at: none,
        completed-at: none,
        energy-savings-achieved: u0,
        created-at: block-height
      }
    )
    
    (var-set project-nonce project-id)
    (ok project-id)
  )
)

;; Start project (contractor only)
(define-public (start-project (project-id uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (contractor-auth (unwrap! (map-get? contractor-principals { contractor: tx-sender }) err-not-contractor))
    )
    (asserts! (is-eq (get contractor-id project) (get contractor-id contractor-auth)) err-unauthorized)
    (asserts! (is-eq (get status project) project-status-proposed) err-invalid-data)
    
    (map-set projects
      { project-id: project-id }
      (merge project {
        status: project-status-in-progress,
        started-at: (some block-height)
      })
    )
    
    (ok true)
  )
)

;; Complete project
(define-public (complete-project
  (project-id uint)
  (energy-savings uint))
  (let
    (
      (project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
      (contractor-auth (unwrap! (map-get? contractor-principals { contractor: tx-sender }) err-not-contractor))
      (contractor (unwrap! (map-get? contractors { contractor-id: (get contractor-id contractor-auth) }) err-not-found))
    )
    (asserts! (is-eq (get contractor-id project) (get contractor-id contractor-auth)) err-unauthorized)
    (asserts! (is-eq (get status project) project-status-in-progress) err-invalid-data)
    
    (map-set projects
      { project-id: project-id }
      (merge project {
        status: project-status-completed,
        completed-at: (some block-height),
        energy-savings-achieved: energy-savings
      })
    )
    
    (map-set contractors
      { contractor-id: (get contractor-id contractor-auth) }
      (merge contractor { projects-completed: (+ (get projects-completed contractor) u1) })
    )
    
    (ok true)
  )
)

;; Read-Only Functions

;; Get auditor details
(define-read-only (get-auditor (auditor-id uint))
  (map-get? auditors { auditor-id: auditor-id })
)

;; Get property details
(define-read-only (get-property (homeowner principal))
  (map-get? properties { homeowner: homeowner })
)

;; Get audit details
(define-read-only (get-audit (audit-id uint))
  (map-get? audits { audit-id: audit-id })
)

;; Get recommendation
(define-read-only (get-recommendation (recommendation-id uint))
  (map-get? recommendations { recommendation-id: recommendation-id })
)

;; Get contractor details
(define-read-only (get-contractor (contractor-id uint))
  (map-get? contractors { contractor-id: contractor-id })
)

;; Get project details
(define-read-only (get-project (project-id uint))
  (map-get? projects { project-id: project-id })
)

;; Check if user is auditor
(define-read-only (is-auditor (user principal))
  (is-some (map-get? auditor-principals { auditor: user }))
)

;; Check if user is contractor
(define-read-only (is-contractor (user principal))
  (is-some (map-get? contractor-principals { contractor: user }))
)

;; Get nonces
(define-read-only (get-nonces)
  (ok {
    auditor-nonce: (var-get auditor-nonce),
    audit-nonce: (var-get audit-nonce),
    recommendation-nonce: (var-get recommendation-nonce),
    contractor-nonce: (var-get contractor-nonce),
    project-nonce: (var-get project-nonce)
  })
)

