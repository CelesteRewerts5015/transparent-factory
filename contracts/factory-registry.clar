;; title: factory-registry
;; version: 1.0.0
;; summary: On-chain registry maintaining records for factory and proofs
;; description: Comprehensive factory management system for tracking manufacturing operations and product provenance

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-FACTORY-NOT-FOUND (err u101))
(define-constant ERR-FACTORY-ALREADY-EXISTS (err u102))
(define-constant ERR-BATCH-NOT-FOUND (err u103))
(define-constant ERR-INVALID-INPUT (err u104))
(define-constant ERR-NOT-OPERATOR (err u105))
(define-constant ERR-FACTORY-NOT-ACTIVE (err u106))
(define-constant ERR-BATCH-COMPLETED (err u107))
(define-constant ERR-INVALID-STATUS (err u108))

;; Status Constants
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-INACTIVE u2)
(define-constant STATUS-IN-PROGRESS u3)
(define-constant STATUS-COMPLETED u4)
(define-constant STATUS-FAILED u5)

;; Data Variables
(define-data-var factory-nonce uint u0)
(define-data-var batch-nonce uint u0)
(define-data-var proof-nonce uint u0)
(define-data-var total-factories uint u0)
(define-data-var total-batches uint u0)

;; Data Maps
(define-map factories
  principal
  {
    name: (string-ascii 100),
    location: (string-ascii 200),
    active: bool,
    batches-produced: uint,
    registered-at: uint,
    certification: (string-ascii 100)
  }
)

(define-map operators
  { factory: principal, operator: principal }
  {
    role: (string-ascii 50),
    authorized: bool,
    added-at: uint
  }
)

(define-map product-batches
  uint
  {
    factory: principal,
    product-name: (string-ascii 100),
    batch-number: (string-ascii 50),
    quantity: uint,
    start-time: uint,
    end-time: uint,
    status: uint,
    quality-score: uint
  }
)

(define-map manufacturing-steps
  { batch-id: uint, step-index: uint }
  {
    step-name: (string-ascii 100),
    operator: principal,
    timestamp: uint,
    data-hash: (buff 32),
    notes: (string-ascii 200)
  }
)

(define-map quality-proofs
  uint
  {
    batch-id: uint,
    proof-type: (string-ascii 50),
    proof-hash: (buff 32),
    inspector: principal,
    timestamp: uint,
    passed: bool
  }
)

(define-map batch-step-count
  uint
  uint
)

;; Private Functions

(define-private (is-factory-active (factory principal))
  (match (map-get? factories factory)
    factory-data (get active factory-data)
    false
  )
)

(define-private (is-operator-authorized (factory principal) (operator principal))
  (match (map-get? operators { factory: factory, operator: operator })
    operator-data (get authorized operator-data)
    false
  )
)

(define-private (increment-batch-count (factory principal))
  (match (map-get? factories factory)
    factory-data
      (map-set factories factory
        (merge factory-data { batches-produced: (+ (get batches-produced factory-data) u1) })
      )
    false
  )
)

;; Read-Only Functions

(define-read-only (get-factory (factory principal))
  (map-get? factories factory)
)

(define-read-only (get-operator (factory principal) (operator principal))
  (map-get? operators { factory: factory, operator: operator })
)

(define-read-only (get-batch (batch-id uint))
  (map-get? product-batches batch-id)
)

(define-read-only (get-manufacturing-step (batch-id uint) (step-index uint))
  (map-get? manufacturing-steps { batch-id: batch-id, step-index: step-index })
)

(define-read-only (get-quality-proof (proof-id uint))
  (map-get? quality-proofs proof-id)
)

(define-read-only (get-batch-step-count (batch-id uint))
  (default-to u0 (map-get? batch-step-count batch-id))
)

(define-read-only (get-factory-nonce)
  (var-get factory-nonce)
)

(define-read-only (get-batch-nonce)
  (var-get batch-nonce)
)

(define-read-only (get-total-factories)
  (var-get total-factories)
)

(define-read-only (get-total-batches)
  (var-get total-batches)
)

;; Public Functions

(define-public (register-factory (factory principal) (name (string-ascii 100)) (location (string-ascii 200)) (certification (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? factories factory)) ERR-FACTORY-ALREADY-EXISTS)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (map-set factories factory {
      name: name,
      location: location,
      active: true,
      batches-produced: u0,
      registered-at: stacks-block-height,
      certification: certification
    })
    (var-set factory-nonce (+ (var-get factory-nonce) u1))
    (var-set total-factories (+ (var-get total-factories) u1))
    (ok factory)
  )
)

(define-public (deactivate-factory (factory principal))
  (let ((factory-data (unwrap! (map-get? factories factory) ERR-FACTORY-NOT-FOUND)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set factories factory (merge factory-data { active: false }))
    (ok true)
  )
)

(define-public (add-operator (factory principal) (operator principal) (role (string-ascii 50)))
  (begin
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender factory)) ERR-NOT-AUTHORIZED)
    (asserts! (is-factory-active factory) ERR-FACTORY-NOT-ACTIVE)
    (map-set operators
      { factory: factory, operator: operator }
      {
        role: role,
        authorized: true,
        added-at: stacks-block-height
      }
    )
    (ok true)
  )
)

(define-public (create-batch (factory principal) (product-name (string-ascii 100)) (batch-number (string-ascii 50)) (quantity uint))
  (let
    (
      (batch-id (var-get batch-nonce))
    )
    (asserts! (is-operator-authorized factory tx-sender) ERR-NOT-OPERATOR)
    (asserts! (> quantity u0) ERR-INVALID-INPUT)
    (map-set product-batches batch-id {
      factory: factory,
      product-name: product-name,
      batch-number: batch-number,
      quantity: quantity,
      start-time: stacks-block-height,
      end-time: u0,
      status: STATUS-IN-PROGRESS,
      quality-score: u0
    })
    (map-set batch-step-count batch-id u0)
    (increment-batch-count factory)
    (var-set batch-nonce (+ batch-id u1))
    (var-set total-batches (+ (var-get total-batches) u1))
    (ok batch-id)
  )
)

(define-public (add-manufacturing-step (batch-id uint) (step-name (string-ascii 100)) (data-hash (buff 32)) (notes (string-ascii 200)))
  (let
    (
      (batch (unwrap! (map-get? product-batches batch-id) ERR-BATCH-NOT-FOUND))
      (step-index (get-batch-step-count batch-id))
    )
    (asserts! (is-operator-authorized (get factory batch) tx-sender) ERR-NOT-OPERATOR)
    (asserts! (is-eq (get status batch) STATUS-IN-PROGRESS) ERR-BATCH-COMPLETED)
    (map-set manufacturing-steps
      { batch-id: batch-id, step-index: step-index }
      {
        step-name: step-name,
        operator: tx-sender,
        timestamp: stacks-block-height,
        data-hash: data-hash,
        notes: notes
      }
    )
    (map-set batch-step-count batch-id (+ step-index u1))
    (ok step-index)
  )
)

(define-public (submit-quality-proof (batch-id uint) (proof-type (string-ascii 50)) (proof-hash (buff 32)) (passed bool))
  (let
    (
      (proof-id (var-get proof-nonce))
      (batch (unwrap! (map-get? product-batches batch-id) ERR-BATCH-NOT-FOUND))
    )
    (asserts! (is-operator-authorized (get factory batch) tx-sender) ERR-NOT-OPERATOR)
    (map-set quality-proofs proof-id {
      batch-id: batch-id,
      proof-type: proof-type,
      proof-hash: proof-hash,
      inspector: tx-sender,
      timestamp: stacks-block-height,
      passed: passed
    })
    (var-set proof-nonce (+ proof-id u1))
    (ok proof-id)
  )
)

(define-public (complete-batch (batch-id uint) (quality-score uint))
  (let
    (
      (batch (unwrap! (map-get? product-batches batch-id) ERR-BATCH-NOT-FOUND))
    )
    (asserts! (is-operator-authorized (get factory batch) tx-sender) ERR-NOT-OPERATOR)
    (asserts! (is-eq (get status batch) STATUS-IN-PROGRESS) ERR-BATCH-COMPLETED)
    (map-set product-batches batch-id
      (merge batch {
        end-time: stacks-block-height,
        status: STATUS-COMPLETED,
        quality-score: quality-score
      })
    )
    (ok true)
  )
)

