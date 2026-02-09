;; Tokenized Apprenticeship Verification Platform
;; A comprehensive system for managing vocational training, certifications, and skill verification

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-invalid-level (err u105))
(define-constant err-expired (err u106))
(define-constant err-revoked (err u107))
(define-constant err-not-completed (err u108))
(define-constant err-invalid-progress (err u109))
(define-constant err-invalid-score (err u110))
(define-constant err-organization-not-authorized (err u111))
(define-constant err-invalid-date (err u112))

;; Skill level constants
(define-constant skill-level-beginner u1)
(define-constant skill-level-intermediate u2)
(define-constant skill-level-advanced u3)
(define-constant skill-level-master u4)

;; Data Variables
(define-data-var organization-id-nonce uint u0)
(define-data-var apprenticeship-id-nonce uint u0)
(define-data-var certificate-id-nonce uint u0)
(define-data-var assessment-id-nonce uint u0)

;; Data Maps

;; Organizations Map - Training institutions and credential issuers
(define-map organizations
  { organization-id: uint }
  {
    name: (string-ascii 100),
    admin: principal,
    authorized: bool,
    total-apprenticeships: uint,
    total-certificates: uint,
    registration-date: uint
  }
)

;; Principal to Organization mapping
(define-map principal-to-organization
  { admin: principal }
  { organization-id: uint }
)

;; Apprenticeships Map - Records of vocational training
(define-map apprenticeships
  { apprenticeship-id: uint }
  {
    organization-id: uint,
    apprentice: principal,
    program-name: (string-ascii 100),
    start-date: uint,
    expected-completion-date: uint,
    actual-completion-date: (optional uint),
    status: (string-ascii 20),
    progress-percentage: uint,
    instructor: principal
  }
)

;; Certificates Map - Verifiable skill certifications
(define-map certificates
  { certificate-id: uint }
  {
    apprenticeship-id: uint,
    apprentice: principal,
    organization-id: uint,
    skill-name: (string-ascii 100),
    skill-level: uint,
    issue-date: uint,
    expiration-date: (optional uint),
    revoked: bool,
    revocation-reason: (optional (string-ascii 200))
  }
)

;; Assessments Map - Skill evaluation records
(define-map assessments
  { assessment-id: uint }
  {
    apprenticeship-id: uint,
    assessor: principal,
    score: uint,
    max-score: uint,
    assessment-date: uint,
    notes: (string-ascii 500)
  }
)

;; User apprenticeships tracking
(define-map user-apprenticeships
  { apprentice: principal, index: uint }
  { apprenticeship-id: uint }
)

(define-map user-apprenticeship-count
  { apprentice: principal }
  { count: uint }
)

;; Organization apprenticeships tracking
(define-map organization-apprenticeships
  { organization-id: uint, index: uint }
  { apprenticeship-id: uint }
)

;; Organization certificates tracking
(define-map organization-certificates
  { organization-id: uint, index: uint }
  { certificate-id: uint }
)

;; Private Functions

(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (is-organization-admin (organization-id uint))
  (match (map-get? organizations { organization-id: organization-id })
    org (is-eq tx-sender (get admin org))
    false
  )
)

(define-private (is-organization-authorized (organization-id uint))
  (match (map-get? organizations { organization-id: organization-id })
    org (get authorized org)
    false
  )
)

(define-private (is-valid-skill-level (level uint))
  (and (>= level skill-level-beginner) (<= level skill-level-master))
)

;; Read-Only Functions

(define-read-only (get-organization (organization-id uint))
  (map-get? organizations { organization-id: organization-id })
)

(define-read-only (get-organization-by-admin (admin principal))
  (match (map-get? principal-to-organization { admin: admin })
    org-mapping (map-get? organizations { organization-id: (get organization-id org-mapping) })
    none
  )
)

(define-read-only (get-apprenticeship (apprenticeship-id uint))
  (map-get? apprenticeships { apprenticeship-id: apprenticeship-id })
)

(define-read-only (get-certificate (certificate-id uint))
  (map-get? certificates { certificate-id: certificate-id })
)

(define-read-only (get-assessment (assessment-id uint))
  (map-get? assessments { assessment-id: assessment-id })
)

(define-read-only (get-user-apprenticeship-count (apprentice principal))
  (default-to { count: u0 } (map-get? user-apprenticeship-count { apprentice: apprentice }))
)

(define-read-only (get-user-apprenticeship-at-index (apprentice principal) (index uint))
  (map-get? user-apprenticeships { apprentice: apprentice, index: index })
)

(define-read-only (get-organization-apprenticeship-at-index (organization-id uint) (index uint))
  (map-get? organization-apprenticeships { organization-id: organization-id, index: index })
)

(define-read-only (get-organization-certificate-at-index (organization-id uint) (index uint))
  (map-get? organization-certificates { organization-id: organization-id, index: index })
)

(define-read-only (verify-certificate (certificate-id uint))
  (match (map-get? certificates { certificate-id: certificate-id })
    cert
    (let
      (
        (is-not-revoked (not (get revoked cert)))
        (is-not-expired 
          (match (get expiration-date cert)
            exp-date (>= exp-date burn-block-height)
            true
          )
        )
      )
      (ok {
        valid: (and is-not-revoked is-not-expired),
        apprentice: (get apprentice cert),
        skill-name: (get skill-name cert),
        skill-level: (get skill-level cert),
        organization-id: (get organization-id cert),
        issue-date: (get issue-date cert),
        revoked: (get revoked cert)
      })
    )
    err-not-found
  )
)

;; Public Functions

;; Organization Management

(define-public (register-organization (name (string-ascii 100)))
  (let
    (
      (new-org-id (+ (var-get organization-id-nonce) u1))
    )
    (asserts! (is-none (map-get? principal-to-organization { admin: tx-sender })) err-already-exists)
    (map-set organizations
      { organization-id: new-org-id }
      {
        name: name,
        admin: tx-sender,
        authorized: false,
        total-apprenticeships: u0,
        total-certificates: u0,
        registration-date: burn-block-height
      }
    )
    (map-set principal-to-organization
      { admin: tx-sender }
      { organization-id: new-org-id }
    )
    (var-set organization-id-nonce new-org-id)
    (ok new-org-id)
  )
)

(define-public (authorize-organization (organization-id uint) (authorized bool))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (match (map-get? organizations { organization-id: organization-id })
      org
      (begin
        (map-set organizations
          { organization-id: organization-id }
          (merge org { authorized: authorized })
        )
        (ok true)
      )
      err-not-found
    )
  )
)

;; Apprenticeship Management

(define-public (create-apprenticeship 
    (apprentice principal)
    (program-name (string-ascii 100))
    (start-date uint)
    (expected-completion-date uint)
    (instructor principal)
  )
  (let
    (
      (org-mapping (unwrap! (map-get? principal-to-organization { admin: tx-sender }) err-unauthorized))
      (organization-id (get organization-id org-mapping))
      (org (unwrap! (map-get? organizations { organization-id: organization-id }) err-not-found))
      (new-apprenticeship-id (+ (var-get apprenticeship-id-nonce) u1))
      (user-count (get count (get-user-apprenticeship-count apprentice)))
    )
    (asserts! (get authorized org) err-organization-not-authorized)
    (asserts! (< start-date expected-completion-date) err-invalid-date)
    (map-set apprenticeships
      { apprenticeship-id: new-apprenticeship-id }
      {
        organization-id: organization-id,
        apprentice: apprentice,
        program-name: program-name,
        start-date: start-date,
        expected-completion-date: expected-completion-date,
        actual-completion-date: none,
        status: "active",
        progress-percentage: u0,
        instructor: instructor
      }
    )
    (map-set user-apprenticeships
      { apprentice: apprentice, index: user-count }
      { apprenticeship-id: new-apprenticeship-id }
    )
    (map-set user-apprenticeship-count
      { apprentice: apprentice }
      { count: (+ user-count u1) }
    )
    (map-set organization-apprenticeships
      { organization-id: organization-id, index: (get total-apprenticeships org) }
      { apprenticeship-id: new-apprenticeship-id }
    )
    (map-set organizations
      { organization-id: organization-id }
      (merge org { total-apprenticeships: (+ (get total-apprenticeships org) u1) })
    )
    (var-set apprenticeship-id-nonce new-apprenticeship-id)
    (ok new-apprenticeship-id)
  )
)

(define-public (update-apprenticeship-progress (apprenticeship-id uint) (progress uint))
  (let
    (
      (apprenticeship (unwrap! (map-get? apprenticeships { apprenticeship-id: apprenticeship-id }) err-not-found))
    )
    (asserts! (or 
      (is-organization-admin (get organization-id apprenticeship))
      (is-eq tx-sender (get instructor apprenticeship))
    ) err-unauthorized)
    (asserts! (<= progress u100) err-invalid-progress)
    (map-set apprenticeships
      { apprenticeship-id: apprenticeship-id }
      (merge apprenticeship { progress-percentage: progress })
    )
    (ok true)
  )
)

(define-public (complete-apprenticeship (apprenticeship-id uint))
  (let
    (
      (apprenticeship (unwrap! (map-get? apprenticeships { apprenticeship-id: apprenticeship-id }) err-not-found))
    )
    (asserts! (or 
      (is-organization-admin (get organization-id apprenticeship))
      (is-eq tx-sender (get instructor apprenticeship))
    ) err-unauthorized)
    (map-set apprenticeships
      { apprenticeship-id: apprenticeship-id }
      (merge apprenticeship {
        status: "completed",
        progress-percentage: u100,
        actual-completion-date: (some burn-block-height)
      })
    )
    (ok true)
  )
)

;; Assessment Management

(define-public (record-assessment
    (apprenticeship-id uint)
    (score uint)
    (max-score uint)
    (notes (string-ascii 500))
  )
  (let
    (
      (apprenticeship (unwrap! (map-get? apprenticeships { apprenticeship-id: apprenticeship-id }) err-not-found))
      (new-assessment-id (+ (var-get assessment-id-nonce) u1))
    )
    (asserts! (or 
      (is-organization-admin (get organization-id apprenticeship))
      (is-eq tx-sender (get instructor apprenticeship))
    ) err-unauthorized)
    (asserts! (<= score max-score) err-invalid-score)
    (asserts! (> max-score u0) err-invalid-score)
    (map-set assessments
      { assessment-id: new-assessment-id }
      {
        apprenticeship-id: apprenticeship-id,
        assessor: tx-sender,
        score: score,
        max-score: max-score,
        assessment-date: burn-block-height,
        notes: notes
      }
    )
    (var-set assessment-id-nonce new-assessment-id)
    (ok new-assessment-id)
  )
)

;; Certificate Management

(define-public (issue-certificate
    (apprenticeship-id uint)
    (skill-name (string-ascii 100))
    (skill-level uint)
    (expiration-date (optional uint))
  )
  (let
    (
      (apprenticeship (unwrap! (map-get? apprenticeships { apprenticeship-id: apprenticeship-id }) err-not-found))
      (org (unwrap! (map-get? organizations { organization-id: (get organization-id apprenticeship) }) err-not-found))
      (new-certificate-id (+ (var-get certificate-id-nonce) u1))
    )
    (asserts! (is-organization-admin (get organization-id apprenticeship)) err-unauthorized)
    (asserts! (get authorized org) err-organization-not-authorized)
    (asserts! (is-valid-skill-level skill-level) err-invalid-level)
    (asserts! (is-eq (get status apprenticeship) "completed") err-not-completed)
    (map-set certificates
      { certificate-id: new-certificate-id }
      {
        apprenticeship-id: apprenticeship-id,
        apprentice: (get apprentice apprenticeship),
        organization-id: (get organization-id apprenticeship),
        skill-name: skill-name,
        skill-level: skill-level,
        issue-date: burn-block-height,
        expiration-date: expiration-date,
        revoked: false,
        revocation-reason: none
      }
    )
    (map-set organization-certificates
      { organization-id: (get organization-id apprenticeship), index: (get total-certificates org) }
      { certificate-id: new-certificate-id }
    )
    (map-set organizations
      { organization-id: (get organization-id apprenticeship) }
      (merge org { total-certificates: (+ (get total-certificates org) u1) })
    )
    (var-set certificate-id-nonce new-certificate-id)
    (ok new-certificate-id)
  )
)

(define-public (revoke-certificate (certificate-id uint) (reason (string-ascii 200)))
  (let
    (
      (cert (unwrap! (map-get? certificates { certificate-id: certificate-id }) err-not-found))
    )
    (asserts! (is-organization-admin (get organization-id cert)) err-unauthorized)
    (asserts! (not (get revoked cert)) err-revoked)
    (map-set certificates
      { certificate-id: certificate-id }
      (merge cert {
        revoked: true,
        revocation-reason: (some reason)
      })
    )
    (ok true)
  )
)

(define-public (renew-certificate (certificate-id uint) (new-expiration-date uint))
  (let
    (
      (cert (unwrap! (map-get? certificates { certificate-id: certificate-id }) err-not-found))
    )
    (asserts! (is-organization-admin (get organization-id cert)) err-unauthorized)
    (asserts! (not (get revoked cert)) err-revoked)
    (asserts! (> new-expiration-date burn-block-height) err-invalid-date)
    (map-set certificates
      { certificate-id: certificate-id }
      (merge cert { expiration-date: (some new-expiration-date) })
    )
    (ok true)
  )
)

;; Administrative Functions

(define-public (update-contract-owner (new-owner principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok true)
  )
)


