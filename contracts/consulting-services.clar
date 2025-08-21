;; Consulting Services Contract
;; Manages consultant profiles, registration, and reputation system

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-CONSULTANT-EXISTS (err u101))
(define-constant ERR-CONSULTANT-NOT-FOUND (err u102))
(define-constant ERR-INVALID-INPUT (err u103))
(define-constant ERR-INVALID-RATING (err u104))
(define-constant ERR-ALREADY-RATED (err u105))

;; Data Variables
(define-data-var next-consultant-id uint u1)
(define-data-var platform-fee-percentage uint u5) ;; 5% platform fee

;; Data Maps
(define-map consultants
  { consultant-id: uint }
  {
    principal: principal,
    name: (string-ascii 100),
    expertise-areas: (list 10 (string-ascii 50)),
    hourly-rate: uint,
    rating: uint,
    total-ratings: uint,
    total-projects: uint,
    active: bool,
    created-at: uint
  }
)

(define-map consultant-by-principal
  { principal: principal }
  { consultant-id: uint }
)

(define-map project-ratings
  { project-id: uint, rater: principal }
  {
    consultant-id: uint,
    rating: uint,
    comment: (string-ascii 500),
    created-at: uint
  }
)

(define-map consultant-reviews
  { consultant-id: uint, review-id: uint }
  {
    project-id: uint,
    client: principal,
    rating: uint,
    comment: (string-ascii 500),
    created-at: uint
  }
)

(define-data-var next-review-id uint u1)

;; Public Functions

;; Register as a consultant
(define-public (register-consultant
  (name (string-ascii 100))
  (expertise-areas (list 10 (string-ascii 50)))
  (hourly-rate uint))
  (let
    (
      (consultant-id (var-get next-consultant-id))
      (caller tx-sender)
    )
    ;; Validate inputs
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len expertise-areas) u0) ERR-INVALID-INPUT)
    (asserts! (> hourly-rate u0) ERR-INVALID-INPUT)
    (asserts! (< hourly-rate u10000) ERR-INVALID-INPUT) ;; Max $100/hour in cents

    ;; Check if consultant already exists
    (asserts! (is-none (map-get? consultant-by-principal { principal: caller })) ERR-CONSULTANT-EXISTS)

    ;; Create consultant profile
    (map-set consultants
      { consultant-id: consultant-id }
      {
        principal: caller,
        name: name,
        expertise-areas: expertise-areas,
        hourly-rate: hourly-rate,
        rating: u0,
        total-ratings: u0,
        total-projects: u0,
        active: true,
        created-at: block-height
      }
    )

    ;; Map principal to consultant ID
    (map-set consultant-by-principal
      { principal: caller }
      { consultant-id: consultant-id }
    )

    ;; Increment next consultant ID
    (var-set next-consultant-id (+ consultant-id u1))

    (ok consultant-id)
  )
)

;; Update consultant profile
(define-public (update-consultant-profile
  (name (string-ascii 100))
  (expertise-areas (list 10 (string-ascii 50)))
  (hourly-rate uint))
  (let
    (
      (caller tx-sender)
      (consultant-lookup (map-get? consultant-by-principal { principal: caller }))
    )
    ;; Validate inputs
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len expertise-areas) u0) ERR-INVALID-INPUT)
    (asserts! (> hourly-rate u0) ERR-INVALID-INPUT)
    (asserts! (< hourly-rate u10000) ERR-INVALID-INPUT)

    ;; Check if consultant exists
    (asserts! (is-some consultant-lookup) ERR-CONSULTANT-NOT-FOUND)

    (let
      (
        (consultant-id (get consultant-id (unwrap! consultant-lookup ERR-CONSULTANT-NOT-FOUND)))
        (current-consultant (unwrap! (map-get? consultants { consultant-id: consultant-id }) ERR-CONSULTANT-NOT-FOUND))
      )
      ;; Update consultant profile
      (map-set consultants
        { consultant-id: consultant-id }
        (merge current-consultant {
          name: name,
          expertise-areas: expertise-areas,
          hourly-rate: hourly-rate
        })
      )

      (ok consultant-id)
    )
  )
)

;; Toggle consultant active status
(define-public (toggle-consultant-status)
  (let
    (
      (caller tx-sender)
      (consultant-lookup (map-get? consultant-by-principal { principal: caller }))
    )
    ;; Check if consultant exists
    (asserts! (is-some consultant-lookup) ERR-CONSULTANT-NOT-FOUND)

    (let
      (
        (consultant-id (get consultant-id (unwrap! consultant-lookup ERR-CONSULTANT-NOT-FOUND)))
        (current-consultant (unwrap! (map-get? consultants { consultant-id: consultant-id }) ERR-CONSULTANT-NOT-FOUND))
      )
      ;; Toggle active status
      (map-set consultants
        { consultant-id: consultant-id }
        (merge current-consultant {
          active: (not (get active current-consultant))
        })
      )

      (ok (not (get active current-consultant)))
    )
  )
)

;; Rate a consultant (called after project completion)
(define-public (rate-consultant
  (project-id uint)
  (consultant-id uint)
  (rating uint)
  (comment (string-ascii 500)))
  (let
    (
      (caller tx-sender)
      (review-id (var-get next-review-id))
    )
    ;; Validate rating (1-5 scale)
    (asserts! (and (>= rating u1) (<= rating u5)) ERR-INVALID-RATING)

    ;; Check if already rated this project
    (asserts! (is-none (map-get? project-ratings { project-id: project-id, rater: caller })) ERR-ALREADY-RATED)

    ;; Get consultant info
    (let
      (
        (consultant (unwrap! (map-get? consultants { consultant-id: consultant-id }) ERR-CONSULTANT-NOT-FOUND))
        (current-rating (get rating consultant))
        (total-ratings (get total-ratings consultant))
        (new-total-ratings (+ total-ratings u1))
        (new-average-rating (/ (+ (* current-rating total-ratings) rating) new-total-ratings))
      )
      ;; Record the rating
      (map-set project-ratings
        { project-id: project-id, rater: caller }
        {
          consultant-id: consultant-id,
          rating: rating,
          comment: comment,
          created-at: block-height
        }
      )

      ;; Add to consultant reviews
      (map-set consultant-reviews
        { consultant-id: consultant-id, review-id: review-id }
        {
          project-id: project-id,
          client: caller,
          rating: rating,
          comment: comment,
          created-at: block-height
        }
      )

      ;; Update consultant rating
      (map-set consultants
        { consultant-id: consultant-id }
        (merge consultant {
          rating: new-average-rating,
          total-ratings: new-total-ratings
        })
      )

      ;; Increment review ID
      (var-set next-review-id (+ review-id u1))

      (ok review-id)
    )
  )
)

;; Increment project count for consultant
(define-public (increment-project-count (consultant-id uint))
  (let
    (
      (consultant (unwrap! (map-get? consultants { consultant-id: consultant-id }) ERR-CONSULTANT-NOT-FOUND))
    )
    ;; Only allow contract calls (from project management contract)
    (asserts! (is-eq contract-caller tx-sender) ERR-NOT-AUTHORIZED)

    ;; Update project count
    (map-set consultants
      { consultant-id: consultant-id }
      (merge consultant {
        total-projects: (+ (get total-projects consultant) u1)
      })
    )

    (ok (+ (get total-projects consultant) u1))
  )
)

;; Read-only Functions

;; Get consultant by ID
(define-read-only (get-consultant (consultant-id uint))
  (map-get? consultants { consultant-id: consultant-id })
)

;; Get consultant by principal
(define-read-only (get-consultant-by-principal (principal principal))
  (match (map-get? consultant-by-principal { principal: principal })
    consultant-lookup (map-get? consultants { consultant-id: (get consultant-id consultant-lookup) })
    none
  )
)

;; Get consultant ID by principal
(define-read-only (get-consultant-id-by-principal (principal principal))
  (map-get? consultant-by-principal { principal: principal })
)

;; Get consultant review
(define-read-only (get-consultant-review (consultant-id uint) (review-id uint))
  (map-get? consultant-reviews { consultant-id: consultant-id, review-id: review-id })
)

;; Get project rating
(define-read-only (get-project-rating (project-id uint) (rater principal))
  (map-get? project-ratings { project-id: project-id, rater: rater })
)

;; Check if consultant is active
(define-read-only (is-consultant-active (consultant-id uint))
  (match (map-get? consultants { consultant-id: consultant-id })
    consultant (get active consultant)
    false
  )
)

;; Get platform fee percentage
(define-read-only (get-platform-fee-percentage)
  (var-get platform-fee-percentage)
)

;; Get next consultant ID
(define-read-only (get-next-consultant-id)
  (var-get next-consultant-id)
)

;; Get next review ID
(define-read-only (get-next-review-id)
  (var-get next-review-id)
)

;; Admin Functions

;; Update platform fee (only contract owner)
(define-public (set-platform-fee-percentage (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-fee u20) ERR-INVALID-INPUT) ;; Max 20% fee
    (var-set platform-fee-percentage new-fee)
    (ok new-fee)
  )
)

;; Deactivate consultant (admin function)
(define-public (admin-deactivate-consultant (consultant-id uint))
  (let
    (
      (consultant (unwrap! (map-get? consultants { consultant-id: consultant-id }) ERR-CONSULTANT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (map-set consultants
      { consultant-id: consultant-id }
      (merge consultant { active: false })
    )

    (ok true)
  )
)
