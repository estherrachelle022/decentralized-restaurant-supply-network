;; Food Safety Tracker Contract
;; Track food safety and quality standards throughout supply chain
;; Monitor temperature controls, verify supplier certifications, manage expiration dates, and ensure regulatory compliance

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_TEMPERATURE (err u103))
(define-constant ERR_EXPIRED (err u104))
(define-constant ERR_INVALID_DATA (err u105))

;; Data Variables
(define-data-var next-supplier-id uint u1)
(define-data-var next-product-id uint u1)
(define-data-var next-temperature-log-id uint u1)

;; Data Maps
;; Supplier information
(define-map suppliers
    { supplier-id: uint }
    {
        name: (string-ascii 100),
        certification-level: uint,
        certification-expiry: uint,
        is-active: bool,
        registered-by: principal,
        registration-block: uint
    }
)

;; Product tracking
(define-map products
    { product-id: uint }
    {
        name: (string-ascii 100),
        supplier-id: uint,
        production-date: uint,
        expiry-date: uint,
        batch-number: (string-ascii 50),
        quality-grade: uint,
        is-compliant: bool,
        current-temperature: int,
        created-by: principal
    }
)

;; Temperature logs
(define-map temperature-logs
    { log-id: uint }
    {
        product-id: uint,
        temperature: int,
        timestamp: uint,
        location: (string-ascii 100),
        recorded-by: principal,
        is-within-range: bool
    }
)

;; Compliance records
(define-map compliance-records
    { product-id: uint }
    {
        last-inspection-date: uint,
        inspector: principal,
        compliance-score: uint,
        violations: uint,
        corrective-actions-required: bool,
        notes: (string-ascii 200)
    }
)

;; Read-only functions

;; Get supplier information
(define-read-only (get-supplier (supplier-id uint))
    (map-get? suppliers { supplier-id: supplier-id })
)

;; Get product information
(define-read-only (get-product (product-id uint))
    (map-get? products { product-id: product-id })
)

;; Get temperature log
(define-read-only (get-temperature-log (log-id uint))
    (map-get? temperature-logs { log-id: log-id })
)

;; Get compliance record
(define-read-only (get-compliance-record (product-id uint))
    (map-get? compliance-records { product-id: product-id })
)

;; Check if product is expired
(define-read-only (is-product-expired (product-id uint))
    (match (map-get? products { product-id: product-id })
        product (> stacks-block-height (get expiry-date product))
        false
    )
)

;; Check if supplier certification is valid
(define-read-only (is-supplier-certification-valid (supplier-id uint))
    (match (map-get? suppliers { supplier-id: supplier-id })
        supplier (and 
                    (get is-active supplier)
                    (> (get certification-expiry supplier) stacks-block-height)
                 )
        false
    )
)

;; Get current supplier ID counter
(define-read-only (get-next-supplier-id)
    (var-get next-supplier-id)
)

;; Get current product ID counter
(define-read-only (get-next-product-id)
    (var-get next-product-id)
)

;; Public functions

;; Register a new supplier
(define-public (register-supplier (name (string-ascii 100)) (certification-level uint) (certification-expiry uint))
    (let
        (
            (supplier-id (var-get next-supplier-id))
        )
        (asserts! (> (len name) u0) ERR_INVALID_DATA)
        (asserts! (> certification-level u0) ERR_INVALID_DATA)
        (asserts! (> certification-expiry stacks-block-height) ERR_INVALID_DATA)
        
        (map-set suppliers
            { supplier-id: supplier-id }
            {
                name: name,
                certification-level: certification-level,
                certification-expiry: certification-expiry,
                is-active: true,
                registered-by: tx-sender,
                registration-block: stacks-block-height
            }
        )
        
        (var-set next-supplier-id (+ supplier-id u1))
        (ok supplier-id)
    )
)

;; Register a new product
(define-public (register-product 
    (name (string-ascii 100)) 
    (supplier-id uint) 
    (production-date uint) 
    (expiry-date uint)
    (batch-number (string-ascii 50))
    (quality-grade uint)
)
    (let
        (
            (product-id (var-get next-product-id))
        )
        (asserts! (> (len name) u0) ERR_INVALID_DATA)
        (asserts! (is-some (map-get? suppliers { supplier-id: supplier-id })) ERR_NOT_FOUND)
        (asserts! (< production-date expiry-date) ERR_INVALID_DATA)
        (asserts! (> quality-grade u0) ERR_INVALID_DATA)
        (asserts! (is-supplier-certification-valid supplier-id) ERR_UNAUTHORIZED)
        
        (map-set products
            { product-id: product-id }
            {
                name: name,
                supplier-id: supplier-id,
                production-date: production-date,
                expiry-date: expiry-date,
                batch-number: batch-number,
                quality-grade: quality-grade,
                is-compliant: true,
                current-temperature: 0,
                created-by: tx-sender
            }
        )
        
        (var-set next-product-id (+ product-id u1))
        (ok product-id)
    )
)

;; Log temperature reading
(define-public (track-temperature 
    (product-id uint) 
    (temperature int) 
    (location (string-ascii 100))
    (min-temp int)
    (max-temp int)
)
    (let
        (
            (log-id (var-get next-temperature-log-id))
            (is-within-range (and (>= temperature min-temp) (<= temperature max-temp)))
        )
        (asserts! (is-some (map-get? products { product-id: product-id })) ERR_NOT_FOUND)
        (asserts! (> (len location) u0) ERR_INVALID_DATA)
        (asserts! (< min-temp max-temp) ERR_INVALID_DATA)
        
        ;; Log the temperature reading
        (map-set temperature-logs
            { log-id: log-id }
            {
                product-id: product-id,
                temperature: temperature,
                timestamp: stacks-block-height,
                location: location,
                recorded-by: tx-sender,
                is-within-range: is-within-range
            }
        )
        
        ;; Update product's current temperature
        (match (map-get? products { product-id: product-id })
            product (map-set products
                        { product-id: product-id }
                        (merge product { current-temperature: temperature })
                    )
            false
        )
        
        (var-set next-temperature-log-id (+ log-id u1))
        
        (if is-within-range
            (ok log-id)
            ERR_INVALID_TEMPERATURE
        )
    )
)

;; Update compliance record
(define-public (update-compliance-record 
    (product-id uint)
    (compliance-score uint)
    (violations uint)
    (corrective-actions-required bool)
    (notes (string-ascii 200))
)
    (begin
        (asserts! (is-some (map-get? products { product-id: product-id })) ERR_NOT_FOUND)
        (asserts! (<= compliance-score u100) ERR_INVALID_DATA)
        
        (map-set compliance-records
            { product-id: product-id }
            {
                last-inspection-date: stacks-block-height,
                inspector: tx-sender,
                compliance-score: compliance-score,
                violations: violations,
                corrective-actions-required: corrective-actions-required,
                notes: notes
            }
        )
        
        ;; Update product compliance status
        (match (map-get? products { product-id: product-id })
            product (map-set products
                        { product-id: product-id }
                        (merge product { is-compliant: (>= compliance-score u70) })
                    )
            false
        )
        
        (ok true)
    )
)

;; Deactivate supplier
(define-public (deactivate-supplier (supplier-id uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        
        (match (map-get? suppliers { supplier-id: supplier-id })
            supplier (begin
                        (map-set suppliers
                            { supplier-id: supplier-id }
                            (merge supplier { is-active: false })
                        )
                        (ok true)
                     )
            ERR_NOT_FOUND
        )
    )
)

;; Update expiry date (emergency function)
(define-public (update-expiry-date (product-id uint) (new-expiry-date uint))
    (begin
        (asserts! (is-some (map-get? products { product-id: product-id })) ERR_NOT_FOUND)
        (asserts! (> new-expiry-date stacks-block-height) ERR_INVALID_DATA)
        
        (match (map-get? products { product-id: product-id })
            product (begin
                        (map-set products
                            { product-id: product-id }
                            (merge product { expiry-date: new-expiry-date })
                        )
                        (ok true)
                     )
            ERR_NOT_FOUND
        )
    )
)

;; title: food-safety-tracker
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

