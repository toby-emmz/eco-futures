;; title: eco-futures
;; version: 1.0.0
;; summary: Carbon credit futures and forward contracts for price discovery and risk management
;; description: This contract enables creation and trading of carbon credit futures contracts,
;;              allowing participants to hedge against price volatility and discover market prices

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-expired (err u103))
(define-constant err-not-expired (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-insufficient-collateral (err u106))
(define-constant err-invalid-amount (err u107))
(define-constant err-contract-not-active (err u108))
(define-constant err-already-settled (err u109))
(define-constant err-invalid-price (err u110))

;; Minimum collateral requirement as percentage (e.g., 20 = 20%)
(define-constant min-collateral-percent u20)

;; data vars
(define-data-var contract-nonce uint u0)
(define-data-var contract-paused bool false)

;; data maps
;; Store futures contract details
(define-map futures-contracts
    uint ;; contract-id
    {
        seller: principal,
        buyer: (optional principal),
        carbon-credits: uint,
        strike-price: uint, ;; price per credit in micro-STX
        expiry-block: uint,
        collateral: uint,
        settled: bool,
        settlement-price: (optional uint)
    }
)

;; Track user positions
(define-map user-positions
    { user: principal, contract-id: uint }
    {
        position-type: (string-ascii 10), ;; "long" or "short"
        active: bool
    }
)

;; Store settlement prices (oracle data)
(define-map settlement-prices
    uint ;; block-height
    uint ;; price per carbon credit
)

;; Track authorized price oracles
(define-map price-oracles principal bool)

;; read only functions

;; Get contract details
(define-read-only (get-futures-contract (contract-id uint))
    (map-get? futures-contracts contract-id)
)

;; Get user position
(define-read-only (get-user-position (user principal) (contract-id uint))
    (map-get? user-positions { user: user, contract-id: contract-id })
)

;; Get settlement price at a specific block
(define-read-only (get-settlement-price (height uint))
    (map-get? settlement-prices height)
)

;; Check if address is authorized oracle
(define-read-only (is-price-oracle (address principal))
    (default-to false (map-get? price-oracles address))
)

;; Check if contract is paused
(define-read-only (is-paused)
    (var-get contract-paused)
)

;; Calculate required collateral
(define-read-only (calculate-collateral (carbon-credits uint) (strike-price uint))
    (/ (* (* carbon-credits strike-price) min-collateral-percent) u100)
)

;; public functions

;; Create a new futures contract (seller creates offer)
(define-public (create-futures-contract
    (carbon-credits uint)
    (strike-price uint)
    (expiry-block uint))
    (let
        (
            (contract-id (+ (var-get contract-nonce) u1))
            (required-collateral (calculate-collateral carbon-credits strike-price))
        )
        ;; Validations
        (asserts! (not (var-get contract-paused)) err-contract-not-active)
        (asserts! (> carbon-credits u0) err-invalid-amount)
        (asserts! (> strike-price u0) err-invalid-price)
        (asserts! (> expiry-block stacks-block-height) err-expired)

        ;; Transfer collateral from seller
        (try! (stx-transfer? required-collateral tx-sender (as-contract tx-sender)))

        ;; Create the contract
        (map-set futures-contracts contract-id
            {
                seller: tx-sender,
                buyer: none,
                carbon-credits: carbon-credits,
                strike-price: strike-price,
                expiry-block: expiry-block,
                collateral: required-collateral,
                settled: false,
                settlement-price: none
            }
        )

        ;; Record seller position
        (map-set user-positions
            { user: tx-sender, contract-id: contract-id }
            { position-type: "short", active: true }
        )

        ;; Increment nonce
        (var-set contract-nonce contract-id)

        (ok contract-id)
    )
)

;; Buy/enter a futures contract (buyer accepts offer)
(define-public (enter-futures-contract (contract-id uint))
    (let
        (
            (contract-data (unwrap! (map-get? futures-contracts contract-id) err-not-found))
            (required-collateral (get collateral contract-data))
        )
        ;; Validations
        (asserts! (not (var-get contract-paused)) err-contract-not-active)
        (asserts! (is-none (get buyer contract-data)) err-already-exists)
        (asserts! (> (get expiry-block contract-data) stacks-block-height) err-expired)
        (asserts! (not (get settled contract-data)) err-already-settled)
        (asserts! (not (is-eq tx-sender (get seller contract-data))) err-unauthorized)

        ;; Transfer collateral from buyer
        (try! (stx-transfer? required-collateral tx-sender (as-contract tx-sender)))

        ;; Update contract with buyer
        (map-set futures-contracts contract-id
            (merge contract-data {
                buyer: (some tx-sender),
                collateral: (+ required-collateral (get collateral contract-data))
            })
        )

        ;; Record buyer position
        (map-set user-positions
            { user: tx-sender, contract-id: contract-id }
            { position-type: "long", active: true }
        )

        (ok true)
    )
)

;; Settle a futures contract after expiry
(define-public (settle-futures-contract (contract-id uint))
    (let
        (
            (contract-data (unwrap! (map-get? futures-contracts contract-id) err-not-found))
            (seller (get seller contract-data))
            (buyer-opt (get buyer contract-data))
            (buyer (unwrap! buyer-opt err-unauthorized))
            (expiry (get expiry-block contract-data))
            (strike-price (get strike-price contract-data))
            (carbon-credits (get carbon-credits contract-data))
            (total-collateral (get collateral contract-data))
            (settlement-price-opt (get-settlement-price expiry))
            (settlement-price (unwrap! settlement-price-opt err-not-found))
        )
        ;; Validations
        (asserts! (>= stacks-block-height expiry) err-not-expired)
        (asserts! (not (get settled contract-data)) err-already-settled)
        (asserts! (is-some buyer-opt) err-not-found)

        ;; Calculate payouts based on settlement price vs strike price
        (let
            (
                (price-diff (if (> settlement-price strike-price)
                    (- settlement-price strike-price)
                    (- strike-price settlement-price)))
                (profit-loss (* carbon-credits price-diff))
                (half-collateral (/ total-collateral u2))
            )
            ;; If settlement > strike: buyer profits (long wins)
            ;; If settlement < strike: seller profits (short wins)
            (if (> settlement-price strike-price)
                ;; Buyer wins - gets their collateral + portion of seller's
                (begin
                    (try! (as-contract (stx-transfer?
                        (if (> profit-loss half-collateral) total-collateral (+ half-collateral profit-loss))
                        tx-sender
                        buyer)))
                    (try! (as-contract (stx-transfer?
                        (if (> profit-loss half-collateral) u0 (- half-collateral profit-loss))
                        tx-sender
                        seller)))
                )
                ;; Seller wins or break-even - gets their collateral + portion of buyer's
                (begin
                    (try! (as-contract (stx-transfer?
                        (if (> profit-loss half-collateral) total-collateral (+ half-collateral profit-loss))
                        tx-sender
                        seller)))
                    (try! (as-contract (stx-transfer?
                        (if (> profit-loss half-collateral) u0 (- half-collateral profit-loss))
                        tx-sender
                        buyer)))
                )
            )

            ;; Mark contract as settled
            (map-set futures-contracts contract-id
                (merge contract-data {
                    settled: true,
                    settlement-price: (some settlement-price)
                })
            )

            ;; Deactivate positions
            (map-set user-positions
                { user: seller, contract-id: contract-id }
                { position-type: "short", active: false }
            )
            (map-set user-positions
                { user: buyer, contract-id: contract-id }
                { position-type: "long", active: false }
            )

            (ok true)
        )
    )
)

;; Cancel an unfilled contract before expiry (only if no buyer)
(define-public (cancel-futures-contract (contract-id uint))
    (let
        (
            (contract-data (unwrap! (map-get? futures-contracts contract-id) err-not-found))
            (seller (get seller contract-data))
            (collateral (get collateral contract-data))
        )
        ;; Validations
        (asserts! (is-eq tx-sender seller) err-unauthorized)
        (asserts! (is-none (get buyer contract-data)) err-unauthorized)
        (asserts! (not (get settled contract-data)) err-already-settled)

        ;; Return collateral to seller
        (try! (as-contract (stx-transfer? collateral tx-sender seller)))

        ;; Mark as settled to prevent further actions
        (map-set futures-contracts contract-id
            (merge contract-data { settled: true })
        )

        ;; Deactivate seller position
        (map-set user-positions
            { user: seller, contract-id: contract-id }
            { position-type: "short", active: false }
        )

        (ok true)
    )
)

;; Oracle function to set settlement price
(define-public (set-settlement-price (height uint) (price uint))
    (begin
        (asserts! (is-price-oracle tx-sender) err-unauthorized)
        (asserts! (> price u0) err-invalid-price)
        (ok (map-set settlement-prices height price))
    )
)

;; Admin functions

;; Add authorized price oracle
(define-public (add-price-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set price-oracles oracle true))
    )
)

;; Remove price oracle
(define-public (remove-price-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-delete price-oracles oracle))
    )
)

;; Pause contract (emergency function)
(define-public (pause-contract)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (var-set contract-paused true))
    )
)

;; Resume contract
(define-public (resume-contract)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (var-set contract-paused false))
    )
)
