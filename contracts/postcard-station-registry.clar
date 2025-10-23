;; Postcard Station Registry Contract
;; Manages postcard dispensing stations with design inventory, cultural themes, landmark proximity, and tourist traffic

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-params (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-insufficient-inventory (err u105))

;; Data Variables
(define-data-var station-counter uint u0)
(define-data-var design-counter uint u0)

;; Data Maps
(define-map stations
  uint
  {
    name: (string-ascii 100),
    operator: principal,
    latitude: int,
    longitude: int,
    landmark-name: (string-ascii 100),
    landmark-distance: uint,
    active: bool,
    total-dispensed: uint,
    cultural-rating: uint,
    tourist-traffic: uint,
    created-at: uint
  }
)

(define-map station-designs
  { station-id: uint, design-id: uint }
  {
    design-name: (string-ascii 100),
    theme: (string-ascii 50),
    artist: principal,
    inventory: uint,
    dispensed: uint,
    popularity: uint,
    seasonal: bool
  }
)

(define-map station-operators
  principal
  (list 20 uint)
)

(define-map design-metadata
  uint
  {
    title: (string-ascii 100),
    description: (string-utf8 256),
    creator: principal,
    cultural-theme: (string-ascii 50),
    created-at: uint
  }
)

;; Read-only functions
(define-read-only (get-station (station-id uint))
  (map-get? stations station-id)
)

(define-read-only (get-station-design (station-id uint) (design-id uint))
  (map-get? station-designs { station-id: station-id, design-id: design-id })
)

(define-read-only (get-operator-stations (operator principal))
  (default-to (list) (map-get? station-operators operator))
)

(define-read-only (get-design-metadata (design-id uint))
  (map-get? design-metadata design-id)
)

(define-read-only (get-station-count)
  (var-get station-counter)
)

(define-read-only (get-design-count)
  (var-get design-counter)
)

(define-read-only (get-station-inventory (station-id uint))
  (let
    (
      (station (unwrap! (get-station station-id) (err err-not-found)))
    )
    (ok (get total-dispensed station))
  )
)

;; Public functions
(define-public (register-station
  (name (string-ascii 100))
  (latitude int)
  (longitude int)
  (landmark-name (string-ascii 100))
  (landmark-distance uint)
)
  (let
    (
      (new-station-id (+ (var-get station-counter) u1))
      (operator-stations (default-to (list) (map-get? station-operators tx-sender)))
    )
    (asserts! (> (len name) u0) err-invalid-params)
    (asserts! (> (len landmark-name) u0) err-invalid-params)
    
    (map-set stations new-station-id
      {
        name: name,
        operator: tx-sender,
        latitude: latitude,
        longitude: longitude,
        landmark-name: landmark-name,
        landmark-distance: landmark-distance,
        active: true,
        total-dispensed: u0,
        cultural-rating: u0,
        tourist-traffic: u0,
        created-at: stacks-block-height
      }
    )
    
    (map-set station-operators tx-sender (unwrap-panic (as-max-len? (append operator-stations new-station-id) u20)))
    (var-set station-counter new-station-id)
    (ok new-station-id)
  )
)

(define-public (add-design-to-station
  (station-id uint)
  (design-name (string-ascii 100))
  (theme (string-ascii 50))
  (artist principal)
  (initial-inventory uint)
  (seasonal bool)
)
  (let
    (
      (station (unwrap! (get-station station-id) err-not-found))
      (new-design-id (+ (var-get design-counter) u1))
    )
    (asserts! (is-eq (get operator station) tx-sender) err-unauthorized)
    (asserts! (get active station) err-invalid-params)
    (asserts! (> initial-inventory u0) err-invalid-params)
    
    (map-set station-designs
      { station-id: station-id, design-id: new-design-id }
      {
        design-name: design-name,
        theme: theme,
        artist: artist,
        inventory: initial-inventory,
        dispensed: u0,
        popularity: u0,
        seasonal: seasonal
      }
    )
    
    (map-set design-metadata new-design-id
      {
        title: design-name,
        description: u"",
        creator: artist,
        cultural-theme: theme,
        created-at: stacks-block-height
      }
    )
    
    (var-set design-counter new-design-id)
    (ok new-design-id)
  )
)

(define-public (dispense-postcard (station-id uint) (design-id uint))
  (let
    (
      (station (unwrap! (get-station station-id) err-not-found))
      (design (unwrap! (get-station-design station-id design-id) err-not-found))
    )
    (asserts! (get active station) err-invalid-params)
    (asserts! (> (get inventory design) u0) err-insufficient-inventory)
    
    ;; Update design inventory and stats
    (map-set station-designs
      { station-id: station-id, design-id: design-id }
      (merge design {
        inventory: (- (get inventory design) u1),
        dispensed: (+ (get dispensed design) u1),
        popularity: (+ (get popularity design) u1)
      })
    )
    
    ;; Update station stats
    (map-set stations station-id
      (merge station {
        total-dispensed: (+ (get total-dispensed station) u1),
        tourist-traffic: (+ (get tourist-traffic station) u1)
      })
    )
    
    (ok true)
  )
)

(define-public (restock-design
  (station-id uint)
  (design-id uint)
  (additional-quantity uint)
)
  (let
    (
      (station (unwrap! (get-station station-id) err-not-found))
      (design (unwrap! (get-station-design station-id design-id) err-not-found))
    )
    (asserts! (is-eq (get operator station) tx-sender) err-unauthorized)
    (asserts! (> additional-quantity u0) err-invalid-params)
    
    (map-set station-designs
      { station-id: station-id, design-id: design-id }
      (merge design {
        inventory: (+ (get inventory design) additional-quantity)
      })
    )
    
    (ok true)
  )
)

(define-public (update-cultural-rating (station-id uint) (new-rating uint))
  (let
    (
      (station (unwrap! (get-station station-id) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-rating u100) err-invalid-params)
    
    (map-set stations station-id
      (merge station { cultural-rating: new-rating })
    )
    
    (ok true)
  )
)

(define-public (toggle-station-status (station-id uint))
  (let
    (
      (station (unwrap! (get-station station-id) err-not-found))
    )
    (asserts! (is-eq (get operator station) tx-sender) err-unauthorized)
    
    (map-set stations station-id
      (merge station { active: (not (get active station)) })
    )
    
    (ok (not (get active station)))
  )
)

;; title: postcard-station-registry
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

