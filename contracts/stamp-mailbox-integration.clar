;; Stamp & Mailbox Integration Contract
;; Links to nearby stamp vendors and mailboxes, tracks mailing completion rates

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-not-found (err u301))
(define-constant err-invalid-params (err u302))
(define-constant err-unauthorized (err u303))
(define-constant err-duplicate-entry (err u304))

;; Distance thresholds in meters
(define-constant max-walking-distance u2000)
(define-constant preferred-distance u500)

;; Data Variables
(define-data-var vendor-counter uint u0)
(define-data-var mailbox-counter uint u0)
(define-data-var mailing-record-counter uint u0)
(define-data-var total-mailings uint u0)

;; Data Maps
(define-map stamp-vendors
  uint
  {
    name: (string-ascii 100),
    location-name: (string-ascii 100),
    latitude: int,
    longitude: int,
    operating-hours: (string-ascii 50),
    stamp-types: (list 10 (string-ascii 30)),
    active: bool,
    verified: bool,
    added-by: principal,
    added-at: uint
  }
)

(define-map mailboxes
  uint
  {
    location-name: (string-ascii 100),
    latitude: int,
    longitude: int,
    collection-times: (string-ascii 100),
    mailbox-type: (string-ascii 30),
    capacity: (string-ascii 20),
    active: bool,
    verified: bool,
    added-by: principal,
    added-at: uint
  }
)

(define-map station-stamp-vendors
  { station-id: uint, vendor-id: uint }
  {
    distance: uint,
    walking-time: uint,
    recommended: bool
  }
)

(define-map station-mailboxes
  { station-id: uint, mailbox-id: uint }
  {
    distance: uint,
    walking-time: uint,
    recommended: bool
  }
)

(define-map mailing-records
  uint
  {
    station-id: uint,
    user: principal,
    vendor-id: (optional uint),
    mailbox-id: uint,
    postcard-design-id: uint,
    mailed-at: uint,
    destination-country: (string-ascii 50),
    completed: bool
  }
)

(define-map station-mailing-stats
  uint
  {
    total-mailed: uint,
    completion-rate: uint,
    avg-time-to-mail: uint,
    most-used-vendor: (optional uint),
    most-used-mailbox: (optional uint)
  }
)

;; Read-only functions
(define-read-only (get-stamp-vendor (vendor-id uint))
  (map-get? stamp-vendors vendor-id)
)

(define-read-only (get-mailbox (mailbox-id uint))
  (map-get? mailboxes mailbox-id)
)

(define-read-only (get-station-vendor-link (station-id uint) (vendor-id uint))
  (map-get? station-stamp-vendors { station-id: station-id, vendor-id: vendor-id })
)

(define-read-only (get-station-mailbox-link (station-id uint) (mailbox-id uint))
  (map-get? station-mailboxes { station-id: station-id, mailbox-id: mailbox-id })
)

(define-read-only (get-mailing-record (record-id uint))
  (map-get? mailing-records record-id)
)

(define-read-only (get-station-mailing-stats (station-id uint))
  (map-get? station-mailing-stats station-id)
)

(define-read-only (get-total-mailings)
  (var-get total-mailings)
)

(define-read-only (calculate-walking-time (distance uint))
  (ok (/ distance u80))
)

;; Public functions
(define-public (register-stamp-vendor
  (name (string-ascii 100))
  (location-name (string-ascii 100))
  (latitude int)
  (longitude int)
  (operating-hours (string-ascii 50))
  (stamp-types (list 10 (string-ascii 30)))
)
  (let
    (
      (new-vendor-id (+ (var-get vendor-counter) u1))
    )
    (asserts! (> (len name) u0) err-invalid-params)
    (asserts! (> (len location-name) u0) err-invalid-params)
    (asserts! (> (len stamp-types) u0) err-invalid-params)
    
    (map-set stamp-vendors new-vendor-id
      {
        name: name,
        location-name: location-name,
        latitude: latitude,
        longitude: longitude,
        operating-hours: operating-hours,
        stamp-types: stamp-types,
        active: true,
        verified: false,
        added-by: tx-sender,
        added-at: stacks-block-height
      }
    )
    
    (var-set vendor-counter new-vendor-id)
    (ok new-vendor-id)
  )
)

(define-public (register-mailbox
  (location-name (string-ascii 100))
  (latitude int)
  (longitude int)
  (collection-times (string-ascii 100))
  (mailbox-type (string-ascii 30))
  (capacity (string-ascii 20))
)
  (let
    (
      (new-mailbox-id (+ (var-get mailbox-counter) u1))
    )
    (asserts! (> (len location-name) u0) err-invalid-params)
    (asserts! (> (len mailbox-type) u0) err-invalid-params)
    
    (map-set mailboxes new-mailbox-id
      {
        location-name: location-name,
        latitude: latitude,
        longitude: longitude,
        collection-times: collection-times,
        mailbox-type: mailbox-type,
        capacity: capacity,
        active: true,
        verified: false,
        added-by: tx-sender,
        added-at: stacks-block-height
      }
    )
    
    (var-set mailbox-counter new-mailbox-id)
    (ok new-mailbox-id)
  )
)

(define-public (link-vendor-to-station
  (station-id uint)
  (vendor-id uint)
  (distance uint)
)
  (let
    (
      (vendor (unwrap! (get-stamp-vendor vendor-id) err-not-found))
      (walking-time (unwrap! (calculate-walking-time distance) err-invalid-params))
      (is-recommended (<= distance preferred-distance))
    )
    (asserts! (get active vendor) err-invalid-params)
    (asserts! (<= distance max-walking-distance) err-invalid-params)
    
    (map-set station-stamp-vendors
      { station-id: station-id, vendor-id: vendor-id }
      {
        distance: distance,
        walking-time: walking-time,
        recommended: is-recommended
      }
    )
    
    (ok true)
  )
)

(define-public (link-mailbox-to-station
  (station-id uint)
  (mailbox-id uint)
  (distance uint)
)
  (let
    (
      (mailbox (unwrap! (get-mailbox mailbox-id) err-not-found))
      (walking-time (unwrap! (calculate-walking-time distance) err-invalid-params))
      (is-recommended (<= distance preferred-distance))
    )
    (asserts! (get active mailbox) err-invalid-params)
    (asserts! (<= distance max-walking-distance) err-invalid-params)
    
    (map-set station-mailboxes
      { station-id: station-id, mailbox-id: mailbox-id }
      {
        distance: distance,
        walking-time: walking-time,
        recommended: is-recommended
      }
    )
    
    (ok true)
  )
)

(define-public (record-mailing
  (station-id uint)
  (vendor-id (optional uint))
  (mailbox-id uint)
  (postcard-design-id uint)
  (destination-country (string-ascii 50))
)
  (let
    (
      (new-record-id (+ (var-get mailing-record-counter) u1))
      (mailbox (unwrap! (get-mailbox mailbox-id) err-not-found))
      (current-stats (default-to
        { total-mailed: u0, completion-rate: u0, avg-time-to-mail: u0, most-used-vendor: none, most-used-mailbox: none }
        (map-get? station-mailing-stats station-id)
      ))
    )
    (asserts! (get active mailbox) err-invalid-params)
    (asserts! (> (len destination-country) u0) err-invalid-params)
    
    (map-set mailing-records new-record-id
      {
        station-id: station-id,
        user: tx-sender,
        vendor-id: vendor-id,
        mailbox-id: mailbox-id,
        postcard-design-id: postcard-design-id,
        mailed-at: stacks-block-height,
        destination-country: destination-country,
        completed: true
      }
    )
    
    (map-set station-mailing-stats station-id
      (merge current-stats {
        total-mailed: (+ (get total-mailed current-stats) u1),
        most-used-mailbox: (some mailbox-id)
      })
    )
    
    (var-set mailing-record-counter new-record-id)
    (var-set total-mailings (+ (var-get total-mailings) u1))
    (ok new-record-id)
  )
)

(define-public (verify-vendor (vendor-id uint))
  (let
    (
      (vendor (unwrap! (get-stamp-vendor vendor-id) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set stamp-vendors vendor-id
      (merge vendor { verified: true })
    )
    
    (ok true)
  )
)

(define-public (verify-mailbox (mailbox-id uint))
  (let
    (
      (mailbox (unwrap! (get-mailbox mailbox-id) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set mailboxes mailbox-id
      (merge mailbox { verified: true })
    )
    
    (ok true)
  )
)

(define-public (toggle-vendor-status (vendor-id uint))
  (let
    (
      (vendor (unwrap! (get-stamp-vendor vendor-id) err-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-eq tx-sender (get added-by vendor))) err-unauthorized)
    
    (map-set stamp-vendors vendor-id
      (merge vendor { active: (not (get active vendor)) })
    )
    
    (ok (not (get active vendor)))
  )
)

(define-public (toggle-mailbox-status (mailbox-id uint))
  (let
    (
      (mailbox (unwrap! (get-mailbox mailbox-id) err-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-eq tx-sender (get added-by mailbox))) err-unauthorized)
    
    (map-set mailboxes mailbox-id
      (merge mailbox { active: (not (get active mailbox)) })
    )
    
    (ok (not (get active mailbox)))
  )
)

;; title: stamp-mailbox-integration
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

