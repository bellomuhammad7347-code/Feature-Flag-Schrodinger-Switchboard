;; title: cohort-confusion-engine
;; version: 1.0.0
;; summary: Assigns users to overlapping, unnamed experiments
;; description: A sophisticated cohort management system that enables complex
;;              experimentation with overlapping user segments and dynamic assignments

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-EXPERIMENT-EXISTS (err u101))
(define-constant ERR-EXPERIMENT-NOT-FOUND (err u102))
(define-constant ERR-INVALID-COHORT (err u103))
(define-constant ERR-USER-ALREADY-ASSIGNED (err u104))
(define-constant ERR-INVALID-WEIGHT (err u105))
(define-constant ERR-EXPERIMENT-INACTIVE (err u106))

;; Data Variables
(define-data-var experiment-counter uint u0)
(define-data-var total-experiments uint u0)

;; Data Maps
;; Store experiment metadata
(define-map experiments
  { experiment-name: (string-ascii 64) }
  {
    id: uint,
    owner: principal,
    total-cohorts: uint,
    active: bool,
    created-at: uint,
    description: (string-utf8 256)
  }
)

;; Store cohort configurations
(define-map cohorts
  { experiment-name: (string-ascii 64), cohort-id: uint }
  {
    cohort-name: (string-utf8 128),
    weight: uint,
    max-users: uint,
    current-users: uint,
    active: bool
  }
)

;; Track user assignments to cohorts
(define-map user-cohort-assignments
  { user: principal, experiment-name: (string-ascii 64) }
  {
    cohort-id: uint,
    assigned-at: uint,
    assignment-hash: (buff 32)
  }
)

;; Track user participation in multiple experiments
(define-map user-experiment-count
  { user: principal }
  { total-experiments: uint }
)

;; Store overlapping experiment relationships
(define-map experiment-overlaps
  { experiment-a: (string-ascii 64), experiment-b: (string-ascii 64) }
  { overlap-allowed: bool, created-at: uint }
)

;; Public Functions

;; Create a new experiment
(define-public (create-experiment (name (string-ascii 64)) (total-cohorts uint) (description (string-utf8 256)))
  (let
    (
      (experiment-id (+ (var-get experiment-counter) u1))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? experiments { experiment-name: name })) ERR-EXPERIMENT-EXISTS)
    (asserts! (> total-cohorts u0) ERR-INVALID-COHORT)
    
    (map-set experiments
      { experiment-name: name }
      {
        id: experiment-id,
        owner: tx-sender,
        total-cohorts: total-cohorts,
        active: true,
        created-at: stacks-block-height,
        description: description
      }
    )
    
    (var-set experiment-counter experiment-id)
    (var-set total-experiments (+ (var-get total-experiments) u1))
    (ok experiment-id)
  )
)

;; Create a cohort within an experiment
(define-public (create-cohort 
  (experiment-name (string-ascii 64)) 
  (cohort-id uint) 
  (cohort-name (string-utf8 128))
  (weight uint)
  (max-users uint))
  (let
    (
      (experiment (unwrap! (map-get? experiments { experiment-name: experiment-name }) ERR-EXPERIMENT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get owner experiment)) ERR-NOT-AUTHORIZED)
    (asserts! (get active experiment) ERR-EXPERIMENT-INACTIVE)
    (asserts! (<= cohort-id (get total-cohorts experiment)) ERR-INVALID-COHORT)
    (asserts! (and (>= weight u0) (<= weight u100)) ERR-INVALID-WEIGHT)
    
    (map-set cohorts
      { experiment-name: experiment-name, cohort-id: cohort-id }
      {
        cohort-name: cohort-name,
        weight: weight,
        max-users: max-users,
        current-users: u0,
        active: true
      }
    )
    (ok true)
  )
)

;; Assign user to a cohort
(define-public (assign-user-to-cohort 
  (user principal) 
  (experiment-name (string-ascii 64)) 
  (cohort-id uint))
  (let
    (
      (experiment (unwrap! (map-get? experiments { experiment-name: experiment-name }) ERR-EXPERIMENT-NOT-FOUND))
      (cohort (unwrap! (map-get? cohorts { experiment-name: experiment-name, cohort-id: cohort-id }) ERR-INVALID-COHORT))
      (assignment-hash (sha256 (concat (concat (unwrap-panic (to-consensus-buff? user)) (unwrap-panic (to-consensus-buff? experiment-name))) (unwrap-panic (to-consensus-buff? stacks-block-height)))))
      (user-exp-data (default-to { total-experiments: u0 } (map-get? user-experiment-count { user: user })))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (get active experiment) ERR-EXPERIMENT-INACTIVE)
    (asserts! (get active cohort) ERR-INVALID-COHORT)
    (asserts! (is-none (map-get? user-cohort-assignments { user: user, experiment-name: experiment-name })) ERR-USER-ALREADY-ASSIGNED)
    (asserts! (< (get current-users cohort) (get max-users cohort)) ERR-INVALID-COHORT)
    
    ;; Create assignment
    (map-set user-cohort-assignments
      { user: user, experiment-name: experiment-name }
      {
        cohort-id: cohort-id,
        assigned-at: stacks-block-height,
        assignment-hash: assignment-hash
      }
    )
    
    ;; Update cohort user count
    (map-set cohorts
      { experiment-name: experiment-name, cohort-id: cohort-id }
      (merge cohort { current-users: (+ (get current-users cohort) u1) })
    )
    
    ;; Update user experiment count
    (map-set user-experiment-count
      { user: user }
      { total-experiments: (+ (get total-experiments user-exp-data) u1) }
    )
    
    (ok assignment-hash)
  )
)

;; Toggle experiment active status
(define-public (toggle-experiment-status (experiment-name (string-ascii 64)))
  (let
    (
      (experiment (unwrap! (map-get? experiments { experiment-name: experiment-name }) ERR-EXPERIMENT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get owner experiment)) ERR-NOT-AUTHORIZED)
    
    (map-set experiments
      { experiment-name: experiment-name }
      (merge experiment { active: (not (get active experiment)) })
    )
    (ok (not (get active experiment)))
  )
)

;; Allow experiment overlap
(define-public (set-experiment-overlap 
  (experiment-a (string-ascii 64)) 
  (experiment-b (string-ascii 64))
  (allowed bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? experiments { experiment-name: experiment-a })) ERR-EXPERIMENT-NOT-FOUND)
    (asserts! (is-some (map-get? experiments { experiment-name: experiment-b })) ERR-EXPERIMENT-NOT-FOUND)
    
    (map-set experiment-overlaps
      { experiment-a: experiment-a, experiment-b: experiment-b }
      { overlap-allowed: allowed, created-at: stacks-block-height }
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get experiment details
(define-read-only (get-experiment (experiment-name (string-ascii 64)))
  (ok (map-get? experiments { experiment-name: experiment-name }))
)

;; Get cohort details
(define-read-only (get-cohort (experiment-name (string-ascii 64)) (cohort-id uint))
  (ok (map-get? cohorts { experiment-name: experiment-name, cohort-id: cohort-id }))
)

;; Check user cohort membership
(define-read-only (check-cohort-membership (user principal) (experiment-name (string-ascii 64)))
  (ok (map-get? user-cohort-assignments { user: user, experiment-name: experiment-name }))
)

;; Get user's total experiment participation
(define-read-only (get-user-experiment-count (user principal))
  (ok (default-to { total-experiments: u0 } (map-get? user-experiment-count { user: user })))
)

;; Check if experiments can overlap
(define-read-only (check-experiment-overlap 
  (experiment-a (string-ascii 64)) 
  (experiment-b (string-ascii 64)))
  (ok (map-get? experiment-overlaps { experiment-a: experiment-a, experiment-b: experiment-b }))
)

;; Get total number of experiments
(define-read-only (get-total-experiments)
  (ok (var-get total-experiments))
)

;; Verify assignment hash
(define-read-only (verify-assignment 
  (user principal) 
  (experiment-name (string-ascii 64))
  (expected-hash (buff 32)))
  (match (map-get? user-cohort-assignments { user: user, experiment-name: experiment-name })
    assignment (ok (is-eq (get assignment-hash assignment) expected-hash))
    (ok false)
  )
)

