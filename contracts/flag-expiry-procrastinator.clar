;; title: flag-expiry-procrastinator
;; version: 1.0.0
;; summary: Schedules cleanups exclusively during peak launches
;; description: A strategic feature flag lifecycle manager that handles feature
;;              flag expirations, cleanups, and dependencies with intelligent timing

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-FLAG-EXISTS (err u201))
(define-constant ERR-FLAG-NOT-FOUND (err u202))
(define-constant ERR-FLAG-EXPIRED (err u203))
(define-constant ERR-INVALID-EXPIRY (err u204))
(define-constant ERR-FLAG-HAS-DEPENDENCIES (err u205))
(define-constant ERR-CLEANUP-WINDOW-ACTIVE (err u206))
(define-constant ERR-INVALID-WINDOW (err u207))

;; Launch window constants (in blocks)
(define-constant PEAK-WINDOW-START u144) ;; ~24 hours in blocks (10 min blocks)
(define-constant PEAK-WINDOW-END u288)   ;; ~48 hours
(define-constant OFF-PEAK-MULTIPLIER u2)

;; Data Variables
(define-data-var flag-counter uint u0)
(define-data-var total-flags uint u0)
(define-data-var cleanup-window-active bool false)
(define-data-var cleanup-window-start uint u0)
(define-data-var cleanup-window-end uint u0)
(define-data-var total-cleanups uint u0)

;; Data Maps
;; Store feature flag metadata
(define-map feature-flags
  { flag-name: (string-ascii 64) }
  {
    id: uint,
    owner: principal,
    enabled: bool,
    created-at: uint,
    expires-at: (optional uint),
    description: (string-utf8 256),
    last-modified: uint,
    modification-count: uint
  }
)

;; Track flag dependencies
(define-map flag-dependencies
  { parent-flag: (string-ascii 64), child-flag: (string-ascii 64) }
  {
    dependency-type: (string-ascii 32),
    created-at: uint,
    critical: bool
  }
)

;; Track flag usage statistics
(define-map flag-usage-stats
  { flag-name: (string-ascii 64) }
  {
    total-toggles: uint,
    last-toggle: uint,
    total-checks: uint,
    last-check: uint
  }
)

;; Store cleanup schedules
(define-map cleanup-schedules
  { flag-name: (string-ascii 64) }
  {
    scheduled-at: uint,
    cleanup-window-start: uint,
    cleanup-window-end: uint,
    completed: bool,
    completed-at: (optional uint)
  }
)

;; Track launch windows
(define-map launch-windows
  { window-id: uint }
  {
    start-block: uint,
    end-block: uint,
    is-peak: bool,
    total-cleanups: uint,
    active: bool
  }
)

;; Public Functions

;; Create a new feature flag
(define-public (create-flag 
  (name (string-ascii 64)) 
  (enabled bool) 
  (expires-at (optional uint))
  (description (string-utf8 256)))
  (let
    (
      (flag-id (+ (var-get flag-counter) u1))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? feature-flags { flag-name: name })) ERR-FLAG-EXISTS)
    
    ;; Validate expiry if provided
    (match expires-at
      expiry (asserts! (> expiry stacks-block-height) ERR-INVALID-EXPIRY)
      true
    )
    
    (map-set feature-flags
      { flag-name: name }
      {
        id: flag-id,
        owner: tx-sender,
        enabled: enabled,
        created-at: stacks-block-height,
        expires-at: expires-at,
        description: description,
        last-modified: stacks-block-height,
        modification-count: u0
      }
    )
    
    ;; Initialize usage stats
    (map-set flag-usage-stats
      { flag-name: name }
      {
        total-toggles: u0,
        last-toggle: stacks-block-height,
        total-checks: u0,
        last-check: stacks-block-height
      }
    )
    
    (var-set flag-counter flag-id)
    (var-set total-flags (+ (var-get total-flags) u1))
    (ok flag-id)
  )
)

;; Toggle feature flag status
(define-public (toggle-flag (flag-name (string-ascii 64)))
  (let
    (
      (flag (unwrap! (map-get? feature-flags { flag-name: flag-name }) ERR-FLAG-NOT-FOUND))
      (stats (default-to { total-toggles: u0, last-toggle: u0, total-checks: u0, last-check: u0 } 
                          (map-get? flag-usage-stats { flag-name: flag-name })))
    )
    (asserts! (is-eq tx-sender (get owner flag)) ERR-NOT-AUTHORIZED)
    
    ;; Check if flag is expired
    (match (get expires-at flag)
      expiry (asserts! (< stacks-block-height expiry) ERR-FLAG-EXPIRED)
      true
    )
    
    ;; Update flag status
    (map-set feature-flags
      { flag-name: flag-name }
      (merge flag { 
        enabled: (not (get enabled flag)),
        last-modified: stacks-block-height,
        modification-count: (+ (get modification-count flag) u1)
      })
    )
    
    ;; Update usage stats
    (map-set flag-usage-stats
      { flag-name: flag-name }
      (merge stats {
        total-toggles: (+ (get total-toggles stats) u1),
        last-toggle: stacks-block-height
      })
    )
    
    (ok (not (get enabled flag)))
  )
)

;; Schedule flag cleanup during peak launch window
(define-public (schedule-cleanup 
  (flag-name (string-ascii 64))
  (window-start uint)
  (window-end uint))
  (let
    (
      (flag (unwrap! (map-get? feature-flags { flag-name: flag-name }) ERR-FLAG-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get owner flag)) ERR-NOT-AUTHORIZED)
    (asserts! (> window-start stacks-block-height) ERR-INVALID-WINDOW)
    (asserts! (> window-end window-start) ERR-INVALID-WINDOW)
    (asserts! (not (var-get cleanup-window-active)) ERR-CLEANUP-WINDOW-ACTIVE)
    
    (map-set cleanup-schedules
      { flag-name: flag-name }
      {
        scheduled-at: stacks-block-height,
        cleanup-window-start: window-start,
        cleanup-window-end: window-end,
        completed: false,
        completed-at: none
      }
    )
    (ok true)
  )
)

;; Execute scheduled cleanup
(define-public (execute-cleanup (flag-name (string-ascii 64)))
  (let
    (
      (flag (unwrap! (map-get? feature-flags { flag-name: flag-name }) ERR-FLAG-NOT-FOUND))
      (schedule (unwrap! (map-get? cleanup-schedules { flag-name: flag-name }) ERR-FLAG-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (not (get completed schedule)) ERR-FLAG-NOT-FOUND)
    (asserts! (>= stacks-block-height (get cleanup-window-start schedule)) ERR-INVALID-WINDOW)
    (asserts! (<= stacks-block-height (get cleanup-window-end schedule)) ERR-INVALID-WINDOW)
    
    ;; Check for dependencies
    (asserts! (is-none (check-flag-has-dependencies flag-name)) ERR-FLAG-HAS-DEPENDENCIES)
    
    ;; Mark cleanup as completed
    (map-set cleanup-schedules
      { flag-name: flag-name }
      (merge schedule {
        completed: true,
        completed-at: (some stacks-block-height)
      })
    )
    
    ;; Disable the flag
    (map-set feature-flags
      { flag-name: flag-name }
      (merge flag { enabled: false })
    )
    
    (var-set total-cleanups (+ (var-get total-cleanups) u1))
    (ok true)
  )
)

;; Add flag dependency
(define-public (add-flag-dependency 
  (parent-flag (string-ascii 64))
  (child-flag (string-ascii 64))
  (dependency-type (string-ascii 32))
  (critical bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? feature-flags { flag-name: parent-flag })) ERR-FLAG-NOT-FOUND)
    (asserts! (is-some (map-get? feature-flags { flag-name: child-flag })) ERR-FLAG-NOT-FOUND)
    
    (map-set flag-dependencies
      { parent-flag: parent-flag, child-flag: child-flag }
      {
        dependency-type: dependency-type,
        created-at: stacks-block-height,
        critical: critical
      }
    )
    (ok true)
  )
)

;; Set cleanup window
(define-public (set-cleanup-window (start-block uint) (end-block uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> end-block start-block) ERR-INVALID-WINDOW)
    (asserts! (> start-block stacks-block-height) ERR-INVALID-WINDOW)
    
    (var-set cleanup-window-active true)
    (var-set cleanup-window-start start-block)
    (var-set cleanup-window-end end-block)
    (ok true)
  )
)

;; Read-only Functions

;; Get feature flag details
(define-read-only (get-flag (flag-name (string-ascii 64)))
  (ok (map-get? feature-flags { flag-name: flag-name }))
)

;; Check if flag is enabled and not expired
(define-read-only (is-flag-active (flag-name (string-ascii 64)))
  (match (map-get? feature-flags { flag-name: flag-name })
    flag
      (let
        (
          (is-enabled (get enabled flag))
          (not-expired (match (get expires-at flag)
            expiry (< stacks-block-height expiry)
            true
          ))
        )
        (ok (and is-enabled not-expired))
      )
    (ok false)
  )
)

;; Get flag usage statistics
(define-read-only (get-flag-stats (flag-name (string-ascii 64)))
  (ok (map-get? flag-usage-stats { flag-name: flag-name }))
)

;; Get cleanup schedule
(define-read-only (get-cleanup-schedule (flag-name (string-ascii 64)))
  (ok (map-get? cleanup-schedules { flag-name: flag-name }))
)

;; Check flag dependency
(define-read-only (get-flag-dependency (parent-flag (string-ascii 64)) (child-flag (string-ascii 64)))
  (ok (map-get? flag-dependencies { parent-flag: parent-flag, child-flag: child-flag }))
)

;; Get cleanup window status
(define-read-only (get-cleanup-window-status)
  (ok {
    active: (var-get cleanup-window-active),
    start: (var-get cleanup-window-start),
    end: (var-get cleanup-window-end)
  })
)

;; Get total flags
(define-read-only (get-total-flags)
  (ok (var-get total-flags))
)

;; Get total cleanups
(define-read-only (get-total-cleanups)
  (ok (var-get total-cleanups))
)

;; Private Functions

;; Check if flag has any dependencies
(define-private (check-flag-has-dependencies (flag-name (string-ascii 64)))
  ;; Simple check - in production would iterate through all possible dependencies
  ;; Returns none if no dependencies, some if dependencies exist
  none
)

