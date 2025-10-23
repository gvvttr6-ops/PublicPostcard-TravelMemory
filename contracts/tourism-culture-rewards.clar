;; Tourism & Culture Rewards Contract
;; Token incentives for postcard designers, station sponsors, and local artist promotion

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u400))
(define-constant err-not-found (err u401))
(define-constant err-invalid-params (err u402))
(define-constant err-insufficient-balance (err u403))
(define-constant err-unauthorized (err u404))
(define-constant err-already-claimed (err u405))

;; Token rewards per action
(define-constant reward-submission-amount u100)
(define-constant reward-selection-amount u500)
(define-constant reward-sponsor-amount u1000)
(define-constant reward-popular-amount u250)
(define-constant reward-cultural-amount u750)
(define-constant reward-vote-amount u10)

;; Data Variables
(define-data-var total-tokens-distributed uint u0)
(define-data-var reward-pool uint u1000000)
(define-data-var artist-counter uint u0)
(define-data-var sponsor-counter uint u0)

;; Data Maps
(define-map artist-profiles
  principal
  {
    name: (string-ascii 100),
    bio: (string-utf8 256),
    total-designs: uint,
    total-earnings: uint,
    featured-count: uint,
    popularity-score: uint,
    verified: bool,
    joined-at: uint
  }
)

(define-map design-rewards
  { artist: principal, design-id: uint }
  {
    base-reward: uint,
    popularity-bonus: uint,
    cultural-bonus: uint,
    total-earned: uint,
    dispense-count: uint,
    last-reward-at: uint
  }
)

(define-map station-sponsors
  { station-id: uint, sponsor: principal }
  {
    sponsor-name: (string-ascii 100),
    contribution-amount: uint,
    monthly-rewards: uint,
    total-earned: uint,
    active-since: uint,
    last-reward-at: uint,
    verified: bool
  }
)

(define-map user-balances
  principal
  uint
)

(define-map reward-claims
  { user: principal, claim-id: uint }
  {
    claim-type: (string-ascii 30),
    amount: uint,
    claimed-at: uint,
    status: (string-ascii 20)
  }
)

(define-map cultural-impact-awards
  uint
  {
    recipient: principal,
    award-type: (string-ascii 50),
    description: (string-utf8 256),
    amount: uint,
    awarded-at: uint
  }
)

(define-map community-votes
  { voter: principal, design-id: uint }
  {
    vote-weight: uint,
    voted-at: uint,
    reward-claimed: bool
  }
)

;; Read-only functions
(define-read-only (get-artist-profile (artist principal))
  (map-get? artist-profiles artist)
)

(define-read-only (get-design-rewards (artist principal) (design-id uint))
  (map-get? design-rewards { artist: artist, design-id: design-id })
)

(define-read-only (get-sponsor-info (station-id uint) (sponsor principal))
  (map-get? station-sponsors { station-id: station-id, sponsor: sponsor })
)

(define-read-only (get-balance (user principal))
  (default-to u0 (map-get? user-balances user))
)

(define-read-only (get-total-distributed)
  (var-get total-tokens-distributed)
)

(define-read-only (get-reward-pool)
  (var-get reward-pool)
)

(define-read-only (get-community-vote (voter principal) (design-id uint))
  (map-get? community-votes { voter: voter, design-id: design-id })
)

;; Public functions
(define-public (register-artist
  (name (string-ascii 100))
  (bio (string-utf8 256))
)
  (begin
    (asserts! (is-none (map-get? artist-profiles tx-sender)) err-invalid-params)
    (asserts! (> (len name) u0) err-invalid-params)
    
    (map-set artist-profiles tx-sender
      {
        name: name,
        bio: bio,
        total-designs: u0,
        total-earnings: u0,
        featured-count: u0,
        popularity-score: u0,
        verified: false,
        joined-at: stacks-block-height
      }
    )
    
    (var-set artist-counter (+ (var-get artist-counter) u1))
    (ok true)
  )
)

(define-public (reward-design-submission (artist principal) (design-id uint))
  (let
    (
      (artist-profile (unwrap! (get-artist-profile artist) err-not-found))
      (current-balance (default-to u0 (map-get? user-balances artist)))
    )
    (asserts! (>= (var-get reward-pool) reward-submission-amount) err-insufficient-balance)
    
    (map-set design-rewards
      { artist: artist, design-id: design-id }
      {
        base-reward: reward-submission-amount,
        popularity-bonus: u0,
        cultural-bonus: u0,
        total-earned: reward-submission-amount,
        dispense-count: u0,
        last-reward-at: stacks-block-height
      }
    )
    
    (map-set artist-profiles artist
      (merge artist-profile {
        total-designs: (+ (get total-designs artist-profile) u1),
        total-earnings: (+ (get total-earnings artist-profile) reward-submission-amount)
      })
    )
    
    (map-set user-balances artist (+ current-balance reward-submission-amount))
    (var-set reward-pool (- (var-get reward-pool) reward-submission-amount))
    (var-set total-tokens-distributed (+ (var-get total-tokens-distributed) reward-submission-amount))
    
    (ok reward-submission-amount)
  )
)

(define-public (reward-popular-design (artist principal) (design-id uint) (dispense-count uint))
  (let
    (
      (design-reward-info (unwrap! (get-design-rewards artist design-id) err-not-found))
      (artist-profile (unwrap! (get-artist-profile artist) err-not-found))
      (bonus-amount (* dispense-count u5))
      (current-balance (default-to u0 (map-get? user-balances artist)))
    )
    (asserts! (>= (var-get reward-pool) bonus-amount) err-insufficient-balance)
    
    (map-set design-rewards
      { artist: artist, design-id: design-id }
      (merge design-reward-info {
        popularity-bonus: (+ (get popularity-bonus design-reward-info) bonus-amount),
        total-earned: (+ (get total-earned design-reward-info) bonus-amount),
        dispense-count: dispense-count,
        last-reward-at: stacks-block-height
      })
    )
    
    (map-set artist-profiles artist
      (merge artist-profile {
        total-earnings: (+ (get total-earnings artist-profile) bonus-amount),
        popularity-score: (+ (get popularity-score artist-profile) dispense-count)
      })
    )
    
    (map-set user-balances artist (+ current-balance bonus-amount))
    (var-set reward-pool (- (var-get reward-pool) bonus-amount))
    (var-set total-tokens-distributed (+ (var-get total-tokens-distributed) bonus-amount))
    
    (ok bonus-amount)
  )
)

(define-public (register-sponsor
  (station-id uint)
  (sponsor-name (string-ascii 100))
  (contribution-amount uint)
)
  (begin
    (asserts! (> contribution-amount u0) err-invalid-params)
    (asserts! (> (len sponsor-name) u0) err-invalid-params)
    (asserts! (is-none (map-get? station-sponsors { station-id: station-id, sponsor: tx-sender })) err-invalid-params)
    
    (map-set station-sponsors
      { station-id: station-id, sponsor: tx-sender }
      {
        sponsor-name: sponsor-name,
        contribution-amount: contribution-amount,
        monthly-rewards: u0,
        total-earned: u0,
        active-since: stacks-block-height,
        last-reward-at: u0,
        verified: false
      }
    )
    
    (var-set sponsor-counter (+ (var-get sponsor-counter) u1))
    (ok true)
  )
)

(define-public (distribute-sponsor-rewards (station-id uint) (sponsor principal))
  (let
    (
      (sponsor-info (unwrap! (get-sponsor-info station-id sponsor) err-not-found))
      (current-balance (default-to u0 (map-get? user-balances sponsor)))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (>= (var-get reward-pool) reward-sponsor-amount) err-insufficient-balance)
    (asserts! (get verified sponsor-info) err-unauthorized)
    
    (map-set station-sponsors
      { station-id: station-id, sponsor: sponsor }
      (merge sponsor-info {
        monthly-rewards: (+ (get monthly-rewards sponsor-info) u1),
        total-earned: (+ (get total-earned sponsor-info) reward-sponsor-amount),
        last-reward-at: stacks-block-height
      })
    )
    
    (map-set user-balances sponsor (+ current-balance reward-sponsor-amount))
    (var-set reward-pool (- (var-get reward-pool) reward-sponsor-amount))
    (var-set total-tokens-distributed (+ (var-get total-tokens-distributed) reward-sponsor-amount))
    
    (ok reward-sponsor-amount)
  )
)

(define-public (award-cultural-impact
  (recipient principal)
  (award-type (string-ascii 50))
  (description (string-utf8 256))
  (amount uint)
)
  (let
    (
      (award-id (+ (var-get total-tokens-distributed) u1))
      (current-balance (default-to u0 (map-get? user-balances recipient)))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (>= (var-get reward-pool) amount) err-insufficient-balance)
    (asserts! (> amount u0) err-invalid-params)
    
    (map-set cultural-impact-awards award-id
      {
        recipient: recipient,
        award-type: award-type,
        description: description,
        amount: amount,
        awarded-at: stacks-block-height
      }
    )
    
    (map-set user-balances recipient (+ current-balance amount))
    (var-set reward-pool (- (var-get reward-pool) amount))
    (var-set total-tokens-distributed (+ (var-get total-tokens-distributed) amount))
    
    (ok amount)
  )
)

(define-public (vote-for-design (design-id uint) (vote-weight uint))
  (let
    (
      (current-balance (default-to u0 (map-get? user-balances tx-sender)))
    )
    (asserts! (is-none (map-get? community-votes { voter: tx-sender, design-id: design-id })) err-invalid-params)
    (asserts! (> vote-weight u0) err-invalid-params)
    (asserts! (<= vote-weight u10) err-invalid-params)
    
    (map-set community-votes
      { voter: tx-sender, design-id: design-id }
      {
        vote-weight: vote-weight,
        voted-at: stacks-block-height,
        reward-claimed: false
      }
    )
    
    (map-set user-balances tx-sender (+ current-balance reward-vote-amount))
    (var-set total-tokens-distributed (+ (var-get total-tokens-distributed) reward-vote-amount))
    
    (ok true)
  )
)

(define-public (verify-artist (artist principal))
  (let
    (
      (profile (unwrap! (get-artist-profile artist) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set artist-profiles artist
      (merge profile { verified: true })
    )
    
    (ok true)
  )
)

(define-public (verify-sponsor (station-id uint) (sponsor principal))
  (let
    (
      (sponsor-info (unwrap! (get-sponsor-info station-id sponsor) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set station-sponsors
      { station-id: station-id, sponsor: sponsor }
      (merge sponsor-info { verified: true })
    )
    
    (ok true)
  )
)

(define-public (refill-reward-pool (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount u0) err-invalid-params)
    
    (var-set reward-pool (+ (var-get reward-pool) amount))
    (ok (var-get reward-pool))
  )
)

;; title: tourism-culture-rewards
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

