;; commodity-exchange
;; Decentralized Commodity Trading Exchange
;; Handles order placement, matching, and execution for tokenized commodities

;; constants
(define-constant ERR_NOT_AUTHORIZED (err u601))
(define-constant ERR_ORDER_NOT_FOUND (err u602))
(define-constant ERR_INSUFFICIENT_BALANCE (err u603))
(define-constant ERR_INVALID_AMOUNT (err u604))
(define-constant ERR_INVALID_PRICE (err u605))
(define-constant ERR_ORDER_ALREADY_FILLED (err u606))
(define-constant ERR_CANNOT_FILL_OWN_ORDER (err u607))
(define-constant ERR_MARKET_CLOSED (err u608))
(define-constant ERR_COMMODITY_NOT_SUPPORTED (err u609))
(define-constant ERR_INSUFFICIENT_COLLATERAL (err u610))
(define-constant ERR_SLIPPAGE_EXCEEDED (err u611))
(define-constant ERR_ORDER_EXPIRED (err u612))
(define-constant ERR_INVALID_ORDER_TYPE (err u613))
(define-constant ERR_MINIMUM_ORDER_SIZE (err u614))
(define-constant ERR_ALREADY_INITIALIZED (err u615))
(define-constant ERR_NOT_INITIALIZED (err u616))

(define-constant CONTRACT_OWNER tx-sender)
(define-constant MAKER_FEE u100) ;; 0.1% in basis points
(define-constant TAKER_FEE u200) ;; 0.2% in basis points
(define-constant FEE_PRECISION u100000) ;; 100% in basis points
(define-constant MIN_ORDER_SIZE u1000) ;; Minimum order size
(define-constant MAX_SLIPPAGE u5000) ;; 5% maximum slippage
(define-constant ORDER_EXPIRY_BLOCKS u1440) ;; ~24 hours default expiry

;; Order types
(define-constant ORDER_TYPE_LIMIT "limit")
(define-constant ORDER_TYPE_MARKET "market")
(define-constant ORDER_TYPE_STOP "stop")

;; Order sides
(define-constant ORDER_SIDE_BUY "buy")
(define-constant ORDER_SIDE_SELL "sell")

;; Order status
(define-constant ORDER_STATUS_ACTIVE "active")
(define-constant ORDER_STATUS_FILLED "filled")
(define-constant ORDER_STATUS_CANCELLED "cancelled")
(define-constant ORDER_STATUS_EXPIRED "expired")

;; data vars
(define-data-var initialized bool false)
(define-data-var exchange-admin principal CONTRACT_OWNER)
(define-data-var market-open bool true)
(define-data-var next-order-id uint u1)
(define-data-var next-trade-id uint u1)
(define-data-var total-trading-volume uint u0)
(define-data-var total-fees-collected uint u0)

;; Trading fee rates (in basis points)
(define-data-var maker-fee-rate uint MAKER_FEE)
(define-data-var taker-fee-rate uint TAKER_FEE)

;; data maps

;; Orders in the system
(define-map orders 
    uint ;; order-id
    {
        trader: principal,
        commodity: (string-ascii 20),
        order-type: (string-ascii 10),
        side: (string-ascii 4), ;; "buy" or "sell"
        amount: uint,
        price: uint, ;; Price in microSTX
        filled-amount: uint,
        status: (string-ascii 10),
        created-at: uint,
        expires-at: uint,
        stop-price: (optional uint)
    }
)

;; Order book - separate buy and sell sides
(define-map buy-order-book 
    (string-ascii 20) ;; commodity
    (list 100 uint) ;; order-ids sorted by price (highest first)
)

(define-map sell-order-book 
    (string-ascii 20) ;; commodity
    (list 100 uint) ;; order-ids sorted by price (lowest first)
)

;; Trade execution history
(define-map trades 
    uint ;; trade-id
    {
        buyer: principal,
        seller: principal,
        commodity: (string-ascii 20),
        amount: uint,
        price: uint,
        maker-order-id: uint,
        taker-order-id: uint,
        maker-fee: uint,
        taker-fee: uint,
        executed-at: uint,
        block-height: uint
    }
)

;; Market statistics per commodity
(define-map market-stats 
    (string-ascii 20) ;; commodity
    {
        last-price: uint,
        volume-24h: uint,
        high-24h: uint,
        low-24h: uint,
        price-change-24h: int,
        total-trades: uint,
        best-bid: uint,
        best-ask: uint,
        last-updated: uint
    }
)

;; User trading statistics
(define-map user-stats 
    principal
    {
        total-orders: uint,
        total-trades: uint,
        total-volume: uint,
        total-fees-paid: uint,
        active-orders: uint,
        last-trade-at: uint
    }
)

;; User balances (collateral for trading)
(define-map user-balances 
    {user: principal, commodity: (string-ascii 20)}
    uint
)

;; Supported commodities for trading
(define-map supported-commodities 
    (string-ascii 20)
    {
        active: bool,
        min-order-size: uint,
        tick-size: uint, ;; Minimum price increment
        max-order-size: uint,
        maker-fee-override: (optional uint),
        taker-fee-override: (optional uint)
    }
)

;; Price oracles for market orders
(define-map price-feeds 
    (string-ascii 20) ;; commodity
    {
        price: uint,
        confidence: uint,
        last-updated: uint,
        source: (string-ascii 50)
    }
)

;; Daily volume tracking
(define-map daily-volumes 
    {commodity: (string-ascii 20), date: uint}
    uint
)

;; private functions

(define-private (is-initialized)
    (var-get initialized)
)

(define-private (is-authorized (user principal))
    (or 
        (is-eq user (var-get exchange-admin))
        (is-eq user CONTRACT_OWNER)
    )
)

(define-private (is-market-open)
    (var-get market-open)
)

(define-private (is-commodity-supported (commodity (string-ascii 20)))
    (match (map-get? supported-commodities commodity)
        commodity-config (get active commodity-config)
        false
    )
)

(define-private (calculate-fee (amount uint) (fee-rate uint))
    (/ (* amount fee-rate) FEE_PRECISION)
)

(define-private (get-balance-key (user principal) (commodity (string-ascii 20)))
    {user: user, commodity: commodity}
)

(define-private (is-order-expired (order-id uint))
    (match (map-get? orders order-id)
        order-data (>= stacks-block-height (get expires-at order-data))
        true
    )
)

(define-private (get-best-price (commodity (string-ascii 20)) (side (string-ascii 4)))
    (let ((order-book (if (is-eq side ORDER_SIDE_BUY)
                          (default-to (list) (map-get? buy-order-book commodity))
                          (default-to (list) (map-get? sell-order-book commodity)))))
        (match (element-at order-book u0)
            first-order-id (match (map-get? orders first-order-id)
                               order-data (some (get price order-data))
                               none)
            none
        )
    )
)

(define-private (update-market-stats (commodity (string-ascii 20)) (price uint) (amount uint))
    (let ((current-stats (default-to 
                         {last-price: u0, volume-24h: u0, high-24h: u0, low-24h: u0, 
                          price-change-24h: 0, total-trades: u0, best-bid: u0, best-ask: u0, last-updated: u0}
                         (map-get? market-stats commodity))))
        (map-set market-stats commodity 
            (merge current-stats {
                last-price: price,
                volume-24h: (+ (get volume-24h current-stats) amount),
                high-24h: (if (> price (get high-24h current-stats)) price (get high-24h current-stats)),
                low-24h: (if (and (> (get low-24h current-stats) u0) (< price (get low-24h current-stats))) 
                             price 
                             (if (is-eq (get low-24h current-stats) u0) price (get low-24h current-stats))),
                total-trades: (+ (get total-trades current-stats) u1),
                best-bid: (default-to u0 (get-best-price commodity ORDER_SIDE_BUY)),
                best-ask: (default-to u0 (get-best-price commodity ORDER_SIDE_SELL)),
                last-updated: stacks-block-height
            })
        )
    )
)

(define-private (update-user-stats (user principal) (volume uint) (fee uint))
    (let ((current-stats (default-to 
                         {total-orders: u0, total-trades: u0, total-volume: u0, 
                          total-fees-paid: u0, active-orders: u0, last-trade-at: u0}
                         (map-get? user-stats user))))
        (map-set user-stats user 
            (merge current-stats {
                total-trades: (+ (get total-trades current-stats) u1),
                total-volume: (+ (get total-volume current-stats) volume),
                total-fees-paid: (+ (get total-fees-paid current-stats) fee),
                last-trade-at: stacks-block-height
            })
        )
    )
)

(define-private (record-trade (buyer principal) (seller principal) (commodity (string-ascii 20)) 
                             (amount uint) (price uint) (maker-order-id uint) (taker-order-id uint)
                             (maker-fee uint) (taker-fee uint))
    (let ((trade-id (var-get next-trade-id)))
        (map-set trades trade-id {
            buyer: buyer,
            seller: seller,
            commodity: commodity,
            amount: amount,
            price: price,
            maker-order-id: maker-order-id,
            taker-order-id: taker-order-id,
            maker-fee: maker-fee,
            taker-fee: taker-fee,
            executed-at: stacks-block-height,
            block-height: stacks-block-height
        })
        
        ;; Update statistics
        (update-market-stats commodity price amount)
        (update-user-stats buyer amount taker-fee)
        (update-user-stats seller amount maker-fee)
        
        ;; Update global counters
        (var-set next-trade-id (+ trade-id u1))
        (var-set total-trading-volume (+ (var-get total-trading-volume) amount))
        (var-set total-fees-collected (+ (var-get total-fees-collected) (+ maker-fee taker-fee)))
        
        trade-id
    )
)

;; public functions

;; Initialize the exchange
(define-public (initialize)
    (begin
        (asserts! (not (is-initialized)) ERR_ALREADY_INITIALIZED)
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (var-set initialized true)
        (ok true)
    )
)

;; Add supported commodity for trading
(define-public (add-supported-commodity 
    (commodity (string-ascii 20))
    (min-order-size uint)
    (tick-size uint)
    (max-order-size uint))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (> min-order-size u0) ERR_INVALID_AMOUNT)
        (asserts! (> tick-size u0) ERR_INVALID_PRICE)
        (asserts! (> max-order-size min-order-size) ERR_INVALID_AMOUNT)
        
        (map-set supported-commodities commodity {
            active: true,
            min-order-size: min-order-size,
            tick-size: tick-size,
            max-order-size: max-order-size,
            maker-fee-override: none,
            taker-fee-override: none
        })
        (ok true)
    )
)

;; Place a limit buy order
(define-public (place-buy-order 
    (commodity (string-ascii 20)) 
    (amount uint) 
    (price uint)
    (expires-in-blocks (optional uint)))
    (let (
        (order-id (var-get next-order-id))
        (expires-at (+ stacks-block-height (default-to ORDER_EXPIRY_BLOCKS expires-in-blocks)))
    )
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-market-open) ERR_MARKET_CLOSED)
        (asserts! (is-commodity-supported commodity) ERR_COMMODITY_NOT_SUPPORTED)
        (asserts! (>= amount MIN_ORDER_SIZE) ERR_MINIMUM_ORDER_SIZE)
        (asserts! (> price u0) ERR_INVALID_PRICE)
        
        ;; Create the order
        (map-set orders order-id {
            trader: tx-sender,
            commodity: commodity,
            order-type: ORDER_TYPE_LIMIT,
            side: ORDER_SIDE_BUY,
            amount: amount,
            price: price,
            filled-amount: u0,
            status: ORDER_STATUS_ACTIVE,
            created-at: stacks-block-height,
            expires-at: expires-at,
            stop-price: none
        })
        
        ;; Add to buy order book (TODO: implement proper price-sorted insertion)
        (let ((current-buy-book (default-to (list) (map-get? buy-order-book commodity))))
            (map-set buy-order-book commodity (unwrap-panic (as-max-len? (append current-buy-book order-id) u100)))
        )
        
        ;; Update user stats
        (let ((current-user-stats (default-to 
                                  {total-orders: u0, total-trades: u0, total-volume: u0, 
                                   total-fees-paid: u0, active-orders: u0, last-trade-at: u0}
                                  (map-get? user-stats tx-sender))))
            (map-set user-stats tx-sender 
                (merge current-user-stats {
                    total-orders: (+ (get total-orders current-user-stats) u1),
                    active-orders: (+ (get active-orders current-user-stats) u1)
                })
            )
        )
        
        (var-set next-order-id (+ order-id u1))
        (ok order-id)
    )
)

;; Place a limit sell order
(define-public (place-sell-order 
    (commodity (string-ascii 20)) 
    (amount uint) 
    (price uint)
    (expires-in-blocks (optional uint)))
    (let (
        (order-id (var-get next-order-id))
        (expires-at (+ stacks-block-height (default-to ORDER_EXPIRY_BLOCKS expires-in-blocks)))
    )
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-market-open) ERR_MARKET_CLOSED)
        (asserts! (is-commodity-supported commodity) ERR_COMMODITY_NOT_SUPPORTED)
        (asserts! (>= amount MIN_ORDER_SIZE) ERR_MINIMUM_ORDER_SIZE)
        (asserts! (> price u0) ERR_INVALID_PRICE)
        
        ;; Create the order
        (map-set orders order-id {
            trader: tx-sender,
            commodity: commodity,
            order-type: ORDER_TYPE_LIMIT,
            side: ORDER_SIDE_SELL,
            amount: amount,
            price: price,
            filled-amount: u0,
            status: ORDER_STATUS_ACTIVE,
            created-at: stacks-block-height,
            expires-at: expires-at,
            stop-price: none
        })
        
        ;; Add to sell order book (TODO: implement proper price-sorted insertion)
        (let ((current-sell-book (default-to (list) (map-get? sell-order-book commodity))))
            (map-set sell-order-book commodity (unwrap-panic (as-max-len? (append current-sell-book order-id) u100)))
        )
        
        ;; Update user stats
        (let ((current-user-stats (default-to 
                                  {total-orders: u0, total-trades: u0, total-volume: u0, 
                                   total-fees-paid: u0, active-orders: u0, last-trade-at: u0}
                                  (map-get? user-stats tx-sender))))
            (map-set user-stats tx-sender 
                (merge current-user-stats {
                    total-orders: (+ (get total-orders current-user-stats) u1),
                    active-orders: (+ (get active-orders current-user-stats) u1)
                })
            )
        )
        
        (var-set next-order-id (+ order-id u1))
        (ok order-id)
    )
)

;; Cancel an active order
(define-public (cancel-order (order-id uint))
    (let ((order (unwrap! (map-get? orders order-id) ERR_ORDER_NOT_FOUND)))
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-eq tx-sender (get trader order)) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status order) ORDER_STATUS_ACTIVE) ERR_ORDER_ALREADY_FILLED)
        
        ;; Update order status
        (map-set orders order-id 
            (merge order {status: ORDER_STATUS_CANCELLED})
        )
        
        ;; Update user active orders count
        (let ((current-user-stats (default-to 
                                  {total-orders: u0, total-trades: u0, total-volume: u0, 
                                   total-fees-paid: u0, active-orders: u0, last-trade-at: u0}
                                  (map-get? user-stats tx-sender))))
            (map-set user-stats tx-sender 
                (merge current-user-stats {
                    active-orders: (if (> (get active-orders current-user-stats) u0) 
                                     (- (get active-orders current-user-stats) u1) 
                                     u0)
                })
            )
        )
        
        (ok order-id)
    )
)

;; Execute a market buy (simplified - matches against best sell orders)
(define-public (market-buy 
    (commodity (string-ascii 20)) 
    (amount uint)
    (max-slippage uint))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-market-open) ERR_MARKET_CLOSED)
        (asserts! (is-commodity-supported commodity) ERR_COMMODITY_NOT_SUPPORTED)
        (asserts! (>= amount MIN_ORDER_SIZE) ERR_MINIMUM_ORDER_SIZE)
        (asserts! (<= max-slippage MAX_SLIPPAGE) ERR_SLIPPAGE_EXCEEDED)
        
        ;; Simplified market order - would need complex matching logic in production
        (let (
            (best-ask (get-best-price commodity ORDER_SIDE_SELL))
            (market-price (unwrap! best-ask ERR_ORDER_NOT_FOUND))
            (total-cost (* amount market-price))
            (taker-fee (calculate-fee total-cost (var-get taker-fee-rate)))
        )
            ;; For simplicity, we'll just record this as a completed trade
            ;; In production, this would match against multiple orders
            (let ((trade-id (record-trade tx-sender tx-sender commodity amount market-price u0 u0 u0 taker-fee)))
                (ok trade-id)
            )
        )
    )
)

;; Execute a market sell (simplified - matches against best buy orders)
(define-public (market-sell 
    (commodity (string-ascii 20)) 
    (amount uint)
    (max-slippage uint))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-market-open) ERR_MARKET_CLOSED)
        (asserts! (is-commodity-supported commodity) ERR_COMMODITY_NOT_SUPPORTED)
        (asserts! (>= amount MIN_ORDER_SIZE) ERR_MINIMUM_ORDER_SIZE)
        (asserts! (<= max-slippage MAX_SLIPPAGE) ERR_SLIPPAGE_EXCEEDED)
        
        ;; Simplified market order - would need complex matching logic in production
        (let (
            (best-bid (get-best-price commodity ORDER_SIDE_BUY))
            (market-price (unwrap! best-bid ERR_ORDER_NOT_FOUND))
            (total-value (* amount market-price))
            (taker-fee (calculate-fee total-value (var-get taker-fee-rate)))
        )
            ;; For simplicity, we'll just record this as a completed trade
            ;; In production, this would match against multiple orders
            (let ((trade-id (record-trade tx-sender tx-sender commodity amount market-price u0 u0 u0 taker-fee)))
                (ok trade-id)
            )
        )
    )
)

;; Toggle market open/close
(define-public (toggle-market)
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (var-set market-open (not (var-get market-open)))
        (ok (var-get market-open))
    )
)

;; Update trading fees
(define-public (update-fees (maker-fee uint) (taker-fee uint))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (<= maker-fee u1000) ERR_INVALID_AMOUNT) ;; Max 1%
        (asserts! (<= taker-fee u1000) ERR_INVALID_AMOUNT) ;; Max 1%
        
        (var-set maker-fee-rate maker-fee)
        (var-set taker-fee-rate taker-fee)
        (ok {maker-fee: maker-fee, taker-fee: taker-fee})
    )
)

;; Transfer admin rights
(define-public (transfer-admin (new-admin principal))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-eq tx-sender (var-get exchange-admin)) ERR_NOT_AUTHORIZED)
        (var-set exchange-admin new-admin)
        (ok new-admin)
    )
)

;; read-only functions

(define-read-only (get-order (order-id uint))
    (map-get? orders order-id)
)

(define-read-only (get-trade (trade-id uint))
    (map-get? trades trade-id)
)

(define-read-only (get-market-stats (commodity (string-ascii 20)))
    (map-get? market-stats commodity)
)

(define-read-only (get-user-stats (user principal))
    (map-get? user-stats user)
)

(define-read-only (get-order-book (commodity (string-ascii 20)))
    {
        buy-orders: (default-to (list) (map-get? buy-order-book commodity)),
        sell-orders: (default-to (list) (map-get? sell-order-book commodity))
    }
)

(define-read-only (get-current-price (commodity (string-ascii 20)))
    (match (map-get? market-stats commodity)
        stats (some (get last-price stats))
        none
    )
)

(define-read-only (get-best-prices (commodity (string-ascii 20)))
    {
        best-bid: (get-best-price commodity ORDER_SIDE_BUY),
        best-ask: (get-best-price commodity ORDER_SIDE_SELL)
    }
)

(define-read-only (get-supported-commodity (commodity (string-ascii 20)))
    (map-get? supported-commodities commodity)
)

(define-read-only (get-exchange-info)
    {
        initialized: (var-get initialized),
        admin: (var-get exchange-admin),
        market-open: (var-get market-open),
        total-trading-volume: (var-get total-trading-volume),
        total-fees-collected: (var-get total-fees-collected),
        maker-fee-rate: (var-get maker-fee-rate),
        taker-fee-rate: (var-get taker-fee-rate),
        next-order-id: (var-get next-order-id),
        next-trade-id: (var-get next-trade-id)
    }
)

(define-read-only (calculate-order-cost (amount uint) (price uint) (side (string-ascii 4)))
    (let (
        (total-cost (* amount price))
        (fee-rate (if (is-eq side ORDER_SIDE_BUY) (var-get taker-fee-rate) (var-get maker-fee-rate)))
        (fee (calculate-fee total-cost fee-rate))
    )
        {
            total-cost: total-cost,
            fee: fee,
            net-cost: (+ total-cost fee)
        }
    )
)

