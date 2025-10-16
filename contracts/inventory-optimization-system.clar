;; Inventory Optimization System Contract
;; Optimize restaurant inventory and ordering processes
;; Predict demand patterns, manage perishable goods, coordinate delivery schedules, and minimize food waste

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_NOT_FOUND (err u201))
(define-constant ERR_ALREADY_EXISTS (err u202))
(define-constant ERR_INVALID_DATA (err u203))
(define-constant ERR_INSUFFICIENT_INVENTORY (err u204))
(define-constant ERR_EXPIRED_ITEM (err u205))
(define-constant ERR_ORDER_LIMIT_EXCEEDED (err u206))

;; Data Variables
(define-data-var next-restaurant-id uint u1)
(define-data-var next-item-id uint u1)
(define-data-var next-order-id uint u1)
(define-data-var next-delivery-id uint u1)

;; Data Maps
;; Restaurant information
(define-map restaurants
    { restaurant-id: uint }
    {
        name: (string-ascii 100),
        location: (string-ascii 150),
        capacity: uint,
        daily-avg-customers: uint,
        registered-by: principal,
        is-active: bool,
        registration-block: uint
    }
)

;; Inventory items
(define-map inventory-items
    { item-id: uint }
    {
        restaurant-id: uint,
        item-name: (string-ascii 100),
        category: (string-ascii 50),
        current-stock: uint,
        min-stock-level: uint,
        max-stock-level: uint,
        unit-cost: uint,
        expiry-days: uint,
        is-perishable: bool,
        supplier-id: uint,
        last-updated: uint
    }
)

;; Demand predictions
(define-map demand-predictions
    { item-id: uint, prediction-date: uint }
    {
        predicted-demand: uint,
        confidence-score: uint,
        historical-avg: uint,
        seasonal-factor: uint,
        trend-factor: uint,
        created-by: principal
    }
)

;; Purchase orders
(define-map purchase-orders
    { order-id: uint }
    {
        restaurant-id: uint,
        item-id: uint,
        quantity: uint,
        unit-price: uint,
        total-amount: uint,
        order-date: uint,
        expected-delivery: uint,
        status: (string-ascii 20),
        created-by: principal,
        is-urgent: bool
    }
)

;; Delivery schedules
(define-map delivery-schedules
    { delivery-id: uint }
    {
        order-id: uint,
        restaurant-id: uint,
        scheduled-date: uint,
        actual-delivery-date: uint,
        delivery-window-start: uint,
        delivery-window-end: uint,
        driver: (string-ascii 100),
        status: (string-ascii 20),
        delivery-cost: uint
    }
)

;; Waste tracking
(define-map waste-records
    { item-id: uint, waste-date: uint }
    {
        quantity-wasted: uint,
        waste-reason: (string-ascii 100),
        cost-impact: uint,
        prevention-action: (string-ascii 200),
        recorded-by: principal
    }
)

;; Read-only functions

;; Get restaurant information
(define-read-only (get-restaurant (restaurant-id uint))
    (map-get? restaurants { restaurant-id: restaurant-id })
)

;; Get inventory item
(define-read-only (get-inventory-item (item-id uint))
    (map-get? inventory-items { item-id: item-id })
)

;; Get demand prediction
(define-read-only (get-demand-prediction (item-id uint) (prediction-date uint))
    (map-get? demand-predictions { item-id: item-id, prediction-date: prediction-date })
)

;; Get purchase order
(define-read-only (get-purchase-order (order-id uint))
    (map-get? purchase-orders { order-id: order-id })
)

;; Get delivery schedule
(define-read-only (get-delivery-schedule (delivery-id uint))
    (map-get? delivery-schedules { delivery-id: delivery-id })
)

;; Check if item needs reordering
(define-read-only (needs-reordering (item-id uint))
    (match (map-get? inventory-items { item-id: item-id })
        item (<= (get current-stock item) (get min-stock-level item))
        false
    )
)

;; Calculate optimal order quantity
(define-read-only (calculate-optimal-quantity (item-id uint) (predicted-demand uint))
    (match (map-get? inventory-items { item-id: item-id })
        item (let
                (
                    (current-stock (get current-stock item))
                    (max-stock (get max-stock-level item))
                    (safety-stock (/ (get min-stock-level item) u2))
                    (needed-quantity (- predicted-demand current-stock))
                    (max-order (- max-stock current-stock))
                )
                (if (> predicted-demand current-stock)
                    (if (< needed-quantity max-order) needed-quantity max-order)
                    safety-stock
                )
             )
        u0
    )
)

;; Get waste statistics
(define-read-only (get-waste-record (item-id uint) (waste-date uint))
    (map-get? waste-records { item-id: item-id, waste-date: waste-date })
)

;; Get next restaurant ID
(define-read-only (get-next-restaurant-id)
    (var-get next-restaurant-id)
)

;; Public functions

;; Register a new restaurant
(define-public (register-restaurant 
    (name (string-ascii 100)) 
    (location (string-ascii 150)) 
    (capacity uint) 
    (daily-avg-customers uint)
)
    (let
        (
            (restaurant-id (var-get next-restaurant-id))
        )
        (asserts! (> (len name) u0) ERR_INVALID_DATA)
        (asserts! (> (len location) u0) ERR_INVALID_DATA)
        (asserts! (> capacity u0) ERR_INVALID_DATA)
        
        (map-set restaurants
            { restaurant-id: restaurant-id }
            {
                name: name,
                location: location,
                capacity: capacity,
                daily-avg-customers: daily-avg-customers,
                registered-by: tx-sender,
                is-active: true,
                registration-block: stacks-block-height
            }
        )
        
        (var-set next-restaurant-id (+ restaurant-id u1))
        (ok restaurant-id)
    )
)

;; Add inventory item
(define-public (add-inventory-item
    (restaurant-id uint)
    (item-name (string-ascii 100))
    (category (string-ascii 50))
    (initial-stock uint)
    (min-stock uint)
    (max-stock uint)
    (unit-cost uint)
    (expiry-days uint)
    (is-perishable bool)
    (supplier-id uint)
)
    (let
        (
            (item-id (var-get next-item-id))
        )
        (asserts! (is-some (map-get? restaurants { restaurant-id: restaurant-id })) ERR_NOT_FOUND)
        (asserts! (> (len item-name) u0) ERR_INVALID_DATA)
        (asserts! (< min-stock max-stock) ERR_INVALID_DATA)
        
        (map-set inventory-items
            { item-id: item-id }
            {
                restaurant-id: restaurant-id,
                item-name: item-name,
                category: category,
                current-stock: initial-stock,
                min-stock-level: min-stock,
                max-stock-level: max-stock,
                unit-cost: unit-cost,
                expiry-days: expiry-days,
                is-perishable: is-perishable,
                supplier-id: supplier-id,
                last-updated: stacks-block-height
            }
        )
        
        (var-set next-item-id (+ item-id u1))
        (ok item-id)
    )
)

;; Create demand prediction
(define-public (create-demand-prediction
    (item-id uint)
    (prediction-date uint)
    (predicted-demand uint)
    (confidence-score uint)
    (historical-avg uint)
    (seasonal-factor uint)
    (trend-factor uint)
)
    (begin
        (asserts! (is-some (map-get? inventory-items { item-id: item-id })) ERR_NOT_FOUND)
        (asserts! (<= confidence-score u100) ERR_INVALID_DATA)
        (asserts! (> prediction-date stacks-block-height) ERR_INVALID_DATA)
        
        (map-set demand-predictions
            { item-id: item-id, prediction-date: prediction-date }
            {
                predicted-demand: predicted-demand,
                confidence-score: confidence-score,
                historical-avg: historical-avg,
                seasonal-factor: seasonal-factor,
                trend-factor: trend-factor,
                created-by: tx-sender
            }
        )
        
        (ok true)
    )
)

;; Create purchase order
(define-public (create-purchase-order
    (restaurant-id uint)
    (item-id uint)
    (quantity uint)
    (unit-price uint)
    (expected-delivery uint)
    (is-urgent bool)
)
    (let
        (
            (order-id (var-get next-order-id))
            (total-amount (* quantity unit-price))
        )
        (asserts! (is-some (map-get? restaurants { restaurant-id: restaurant-id })) ERR_NOT_FOUND)
        (asserts! (is-some (map-get? inventory-items { item-id: item-id })) ERR_NOT_FOUND)
        (asserts! (> quantity u0) ERR_INVALID_DATA)
        (asserts! (> expected-delivery stacks-block-height) ERR_INVALID_DATA)
        
        (map-set purchase-orders
            { order-id: order-id }
            {
                restaurant-id: restaurant-id,
                item-id: item-id,
                quantity: quantity,
                unit-price: unit-price,
                total-amount: total-amount,
                order-date: stacks-block-height,
                expected-delivery: expected-delivery,
                status: "pending",
                created-by: tx-sender,
                is-urgent: is-urgent
            }
        )
        
        (var-set next-order-id (+ order-id u1))
        (ok order-id)
    )
)

;; Schedule delivery
(define-public (schedule-delivery
    (order-id uint)
    (scheduled-date uint)
    (delivery-window-start uint)
    (delivery-window-end uint)
    (driver (string-ascii 100))
    (delivery-cost uint)
)
    (let
        (
            (delivery-id (var-get next-delivery-id))
        )
        (asserts! (is-some (map-get? purchase-orders { order-id: order-id })) ERR_NOT_FOUND)
        (asserts! (> scheduled-date stacks-block-height) ERR_INVALID_DATA)
        (asserts! (< delivery-window-start delivery-window-end) ERR_INVALID_DATA)
        
        (match (map-get? purchase-orders { order-id: order-id })
            order (let
                    (
                        (restaurant-id (get restaurant-id order))
                    )
                    (map-set delivery-schedules
                        { delivery-id: delivery-id }
                        {
                            order-id: order-id,
                            restaurant-id: restaurant-id,
                            scheduled-date: scheduled-date,
                            actual-delivery-date: u0,
                            delivery-window-start: delivery-window-start,
                            delivery-window-end: delivery-window-end,
                            driver: driver,
                            status: "scheduled",
                            delivery-cost: delivery-cost
                        }
                    )
                    
                    (var-set next-delivery-id (+ delivery-id u1))
                    (ok delivery-id)
                   )
            ERR_NOT_FOUND
        )
    )
)

;; Update inventory stock
(define-public (update-inventory-stock (item-id uint) (new-stock uint))
    (begin
        (match (map-get? inventory-items { item-id: item-id })
            item (begin
                    (map-set inventory-items
                        { item-id: item-id }
                        (merge item { 
                            current-stock: new-stock,
                            last-updated: stacks-block-height 
                        })
                    )
                    (ok true)
                 )
            ERR_NOT_FOUND
        )
    )
)

;; Track waste
(define-public (track-waste
    (item-id uint)
    (quantity-wasted uint)
    (waste-reason (string-ascii 100))
    (cost-impact uint)
    (prevention-action (string-ascii 200))
)
    (begin
        (asserts! (is-some (map-get? inventory-items { item-id: item-id })) ERR_NOT_FOUND)
        (asserts! (> quantity-wasted u0) ERR_INVALID_DATA)
        (asserts! (> (len waste-reason) u0) ERR_INVALID_DATA)
        
        (map-set waste-records
            { item-id: item-id, waste-date: stacks-block-height }
            {
                quantity-wasted: quantity-wasted,
                waste-reason: waste-reason,
                cost-impact: cost-impact,
                prevention-action: prevention-action,
                recorded-by: tx-sender
            }
        )
        
        ;; Update inventory to reflect wasted items
        (match (map-get? inventory-items { item-id: item-id })
            item (if (>= (get current-stock item) quantity-wasted)
                    (begin
                        (map-set inventory-items
                            { item-id: item-id }
                            (merge item { 
                                current-stock: (- (get current-stock item) quantity-wasted),
                                last-updated: stacks-block-height
                            })
                        )
                        (ok true)
                    )
                    ERR_INSUFFICIENT_INVENTORY
                 )
            ERR_NOT_FOUND
        )
    )
)

;; Complete delivery
(define-public (complete-delivery (delivery-id uint))
    (begin
        (match (map-get? delivery-schedules { delivery-id: delivery-id })
            delivery (begin
                        (map-set delivery-schedules
                            { delivery-id: delivery-id }
                            (merge delivery { 
                                actual-delivery-date: stacks-block-height,
                                status: "completed"
                            })
                        )
                        (ok true)
                     )
            ERR_NOT_FOUND
        )
    )
)

;; title: inventory-optimization-system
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

