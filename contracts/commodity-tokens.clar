;; commodity-tokens
;; Tokenized Commodity Management Contract
;; Handles creation, minting, and management of commodity tokens (oil, gas, metals)

;; constants
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_COMMODITY_EXISTS (err u402))
(define-constant ERR_COMMODITY_NOT_FOUND (err u403))
(define-constant ERR_INSUFFICIENT_BALANCE (err u404))
(define-constant ERR_INVALID_AMOUNT (err u405))
(define-constant ERR_INVALID_RECIPIENT (err u406))
(define-constant ERR_ALREADY_INITIALIZED (err u407))
(define-constant ERR_NOT_INITIALIZED (err u408))
(define-constant ERR_INVALID_PARAMETERS (err u409))
(define-constant ERR_SUPPLY_EXCEEDED (err u410))
(define-constant ERR_MINTING_PAUSED (err u411))
(define-constant ERR_INVALID_GRADE (err u412))
(define-constant ERR_TRANSFER_FAILED (err u413))

(define-constant CONTRACT_OWNER tx-sender)
(define-constant MAX_SUPPLY u1000000000000) ;; 1 trillion units max per commodity
(define-constant MIN_MINT_AMOUNT u1000) ;; Minimum minting amount
(define-constant PRECISION u1000000) ;; 6 decimal precision

;; Quality grades for different commodities
(define-constant OIL_GRADE_WTI "wti-crude")
(define-constant OIL_GRADE_BRENT "brent-crude")
(define-constant OIL_GRADE_HEAVY "heavy-crude")
(define-constant GAS_GRADE_PIPELINE "pipeline-gas")
(define-constant GAS_GRADE_LNG "lng")
(define-constant GAS_GRADE_CNG "cng")
(define-constant METAL_GRADE_24K "24k-gold")
(define-constant METAL_GRADE_999 "999-silver")
(define-constant METAL_GRADE_PLATINUM "platinum-investment")

;; data vars
(define-data-var initialized bool false)
(define-data-var contract-admin principal CONTRACT_OWNER)
(define-data-var minting-paused bool false)
(define-data-var total-commodities uint u0)
(define-data-var next-commodity-id uint u1)

;; data maps

;; Commodity definitions and metadata
(define-map commodities 
    (string-ascii 20) ;; commodity symbol
    {
        id: uint,
        name: (string-ascii 50),
        symbol: (string-ascii 20),
        total-supply: uint,
        max-supply: uint,
        decimals: uint,
        grade: (string-ascii 30),
        unit-size: uint, ;; Base unit size (e.g., barrels for oil, ounces for gold)
        active: bool,
        created-at: uint,
        created-by: principal
    }
)

;; Token balances for each user and commodity
(define-map token-balances 
    {owner: principal, commodity: (string-ascii 20)}
    uint
)

;; Token allowances for transfers
(define-map token-allowances 
    {owner: principal, spender: principal, commodity: (string-ascii 20)}
    uint
)

;; Commodity metadata and specifications
(define-map commodity-metadata 
    (string-ascii 20) ;; commodity symbol
    {
        description: (string-ascii 200),
        origin: (string-ascii 50),
        quality-certificate: (string-ascii 100),
        storage-location: (string-ascii 100),
        expiry-date: (optional uint),
        physical-backing: uint, ;; Percentage of physical backing (basis points)
        reserve-audit-hash: (optional (buff 32))
    }
)

;; Minting history
(define-map minting-history 
    uint ;; mint-id
    {
        commodity: (string-ascii 20),
        amount: uint,
        recipient: principal,
        minter: principal,
        timestamp: uint,
        block-height: uint,
        batch-id: (optional (string-ascii 50))
    }
)

;; Transfer history
(define-map transfer-history 
    uint ;; transfer-id
    {
        commodity: (string-ascii 20),
        from: principal,
        to: principal,
        amount: uint,
        timestamp: uint,
        block-height: uint,
        transaction-type: (string-ascii 20)
    }
)

;; Authorized minters for each commodity
(define-map authorized-minters 
    {commodity: (string-ascii 20), minter: principal}
    bool
)

;; Commodity statistics
(define-map commodity-stats 
    (string-ascii 20)
    {
        total-minted: uint,
        total-burned: uint,
        total-transfers: uint,
        unique-holders: uint,
        last-price: uint, ;; Last known price in microSTX
        last-updated: uint
    }
)

;; Data tracking variables
(define-data-var next-mint-id uint u1)
(define-data-var next-transfer-id uint u1)
(define-data-var total-value-locked uint u0)

;; private functions

(define-private (is-initialized)
    (var-get initialized)
)

(define-private (is-authorized (user principal))
    (or 
        (is-eq user (var-get contract-admin))
        (is-eq user CONTRACT_OWNER)
    )
)

(define-private (commodity-exists (commodity (string-ascii 20)))
    (is-some (map-get? commodities commodity))
)

(define-private (is-valid-grade (grade (string-ascii 30)))
    (or 
        (is-eq grade OIL_GRADE_WTI)
        (is-eq grade OIL_GRADE_BRENT)
        (is-eq grade OIL_GRADE_HEAVY)
        (is-eq grade GAS_GRADE_PIPELINE)
        (is-eq grade GAS_GRADE_LNG)
        (is-eq grade GAS_GRADE_CNG)
        (is-eq grade METAL_GRADE_24K)
        (is-eq grade METAL_GRADE_999)
        (is-eq grade METAL_GRADE_PLATINUM)
    )
)

(define-private (get-balance-key (owner principal) (commodity (string-ascii 20)))
    {owner: owner, commodity: commodity}
)

(define-private (get-allowance-key (owner principal) (spender principal) (commodity (string-ascii 20)))
    {owner: owner, spender: spender, commodity: commodity}
)

(define-private (record-mint (commodity (string-ascii 20)) (amount uint) (recipient principal) (batch-id (optional (string-ascii 50))))
    (let ((mint-id (var-get next-mint-id)))
        (map-set minting-history mint-id {
            commodity: commodity,
            amount: amount,
            recipient: recipient,
            minter: tx-sender,
            timestamp: stacks-block-height,
            block-height: stacks-block-height,
            batch-id: batch-id
        })
        (var-set next-mint-id (+ mint-id u1))
        mint-id
    )
)

(define-private (record-transfer (commodity (string-ascii 20)) (from principal) (to principal) (amount uint) (tx-type (string-ascii 20)))
    (let ((transfer-id (var-get next-transfer-id)))
        (map-set transfer-history transfer-id {
            commodity: commodity,
            from: from,
            to: to,
            amount: amount,
            timestamp: stacks-block-height,
            block-height: stacks-block-height,
            transaction-type: tx-type
        })
        (var-set next-transfer-id (+ transfer-id u1))
        transfer-id
    )
)

(define-private (update-commodity-stats (commodity (string-ascii 20)) (amount uint) (operation (string-ascii 10)))
    (let ((current-stats (default-to {total-minted: u0, total-burned: u0, total-transfers: u0, unique-holders: u0, last-price: u0, last-updated: u0} 
                                    (map-get? commodity-stats commodity))))
        (map-set commodity-stats commodity 
            (if (is-eq operation "mint")
                (merge current-stats {total-minted: (+ (get total-minted current-stats) amount), last-updated: stacks-block-height})
                (if (is-eq operation "burn")
                    (merge current-stats {total-burned: (+ (get total-burned current-stats) amount), last-updated: stacks-block-height})
                    (merge current-stats {total-transfers: (+ (get total-transfers current-stats) u1), last-updated: stacks-block-height})
                )
            )
        )
    )
)

;; public functions

;; Initialize the contract
(define-public (initialize)
    (begin
        (asserts! (not (is-initialized)) ERR_ALREADY_INITIALIZED)
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (var-set initialized true)
        (ok true)
    )
)

;; Create a new commodity token
(define-public (create-commodity-token 
    (name (string-ascii 50)) 
    (symbol (string-ascii 20)) 
    (max-supply uint) 
    (grade (string-ascii 30))
    (unit-size uint))
    (let ((commodity-id (var-get next-commodity-id)))
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (not (commodity-exists symbol)) ERR_COMMODITY_EXISTS)
        (asserts! (is-valid-grade grade) ERR_INVALID_GRADE)
        (asserts! (<= max-supply MAX_SUPPLY) ERR_INVALID_PARAMETERS)
        (asserts! (> unit-size u0) ERR_INVALID_PARAMETERS)
        
        (map-set commodities symbol {
            id: commodity-id,
            name: name,
            symbol: symbol,
            total-supply: u0,
            max-supply: max-supply,
            decimals: u6, ;; Standard 6 decimal places
            grade: grade,
            unit-size: unit-size,
            active: true,
            created-at: stacks-block-height,
            created-by: tx-sender
        })
        
        ;; Initialize commodity stats
        (map-set commodity-stats symbol {
            total-minted: u0,
            total-burned: u0,
            total-transfers: u0,
            unique-holders: u0,
            last-price: u0,
            last-updated: stacks-block-height
        })
        
        (var-set next-commodity-id (+ commodity-id u1))
        (var-set total-commodities (+ (var-get total-commodities) u1))
        (ok commodity-id)
    )
)

;; Mint commodity tokens
(define-public (mint-tokens 
    (commodity (string-ascii 20)) 
    (amount uint) 
    (recipient principal)
    (batch-id (optional (string-ascii 50))))
    (let (
        (commodity-info (unwrap! (map-get? commodities commodity) ERR_COMMODITY_NOT_FOUND))
        (current-balance (default-to u0 (map-get? token-balances (get-balance-key recipient commodity))))
    )
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (not (var-get minting-paused)) ERR_MINTING_PAUSED)
        (asserts! (>= amount MIN_MINT_AMOUNT) ERR_INVALID_AMOUNT)
        (asserts! (get active commodity-info) ERR_COMMODITY_NOT_FOUND)
        
        ;; Check if sender is authorized to mint this commodity
        (asserts! (or 
            (is-authorized tx-sender)
            (default-to false (map-get? authorized-minters {commodity: commodity, minter: tx-sender}))
        ) ERR_NOT_AUTHORIZED)
        
        ;; Check supply limits
        (asserts! (<= (+ (get total-supply commodity-info) amount) (get max-supply commodity-info)) ERR_SUPPLY_EXCEEDED)
        
        ;; Update commodity supply
        (map-set commodities commodity 
            (merge commodity-info {total-supply: (+ (get total-supply commodity-info) amount)})
        )
        
        ;; Update recipient balance
        (map-set token-balances (get-balance-key recipient commodity) (+ current-balance amount))
        
        ;; Record the mint
        (let ((mint-id (record-mint commodity amount recipient batch-id)))
            (update-commodity-stats commodity amount "mint")
            (ok mint-id)
        )
    )
)

;; Transfer tokens between users
(define-public (transfer 
    (commodity (string-ascii 20)) 
    (amount uint) 
    (from principal) 
    (to principal)
    (memo (optional (buff 34))))
    (let (
        (sender-balance (default-to u0 (map-get? token-balances (get-balance-key from commodity))))
        (recipient-balance (default-to u0 (map-get? token-balances (get-balance-key to commodity))))
    )
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (commodity-exists commodity) ERR_COMMODITY_NOT_FOUND)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (>= sender-balance amount) ERR_INSUFFICIENT_BALANCE)
        (asserts! (or (is-eq tx-sender from) (is-authorized tx-sender)) ERR_NOT_AUTHORIZED)
        
        ;; Update balances
        (map-set token-balances (get-balance-key from commodity) (- sender-balance amount))
        (map-set token-balances (get-balance-key to commodity) (+ recipient-balance amount))
        
        ;; Record the transfer
        (let ((transfer-id (record-transfer commodity from to amount "transfer")))
            (update-commodity-stats commodity amount "transfer")
            (ok transfer-id)
        )
    )
)

;; Approve spending allowance
(define-public (approve 
    (commodity (string-ascii 20)) 
    (spender principal) 
    (amount uint))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (commodity-exists commodity) ERR_COMMODITY_NOT_FOUND)
        
        (map-set token-allowances (get-allowance-key tx-sender spender commodity) amount)
        (ok amount)
    )
)

;; Transfer tokens using allowance
(define-public (transfer-from 
    (commodity (string-ascii 20)) 
    (amount uint) 
    (from principal) 
    (to principal))
    (let (
        (allowance (default-to u0 (map-get? token-allowances (get-allowance-key from tx-sender commodity))))
        (sender-balance (default-to u0 (map-get? token-balances (get-balance-key from commodity))))
        (recipient-balance (default-to u0 (map-get? token-balances (get-balance-key to commodity))))
    )
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (commodity-exists commodity) ERR_COMMODITY_NOT_FOUND)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (>= allowance amount) ERR_NOT_AUTHORIZED)
        (asserts! (>= sender-balance amount) ERR_INSUFFICIENT_BALANCE)
        
        ;; Update allowance
        (map-set token-allowances (get-allowance-key from tx-sender commodity) (- allowance amount))
        
        ;; Update balances
        (map-set token-balances (get-balance-key from commodity) (- sender-balance amount))
        (map-set token-balances (get-balance-key to commodity) (+ recipient-balance amount))
        
        ;; Record the transfer
        (let ((transfer-id (record-transfer commodity from to amount "transfer-from")))
            (update-commodity-stats commodity amount "transfer")
            (ok transfer-id)
        )
    )
)

;; Add authorized minter for a commodity
(define-public (add-authorized-minter (commodity (string-ascii 20)) (minter principal))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (commodity-exists commodity) ERR_COMMODITY_NOT_FOUND)
        
        (map-set authorized-minters {commodity: commodity, minter: minter} true)
        (ok true)
    )
)

;; Remove authorized minter
(define-public (remove-authorized-minter (commodity (string-ascii 20)) (minter principal))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (commodity-exists commodity) ERR_COMMODITY_NOT_FOUND)
        
        (map-delete authorized-minters {commodity: commodity, minter: minter})
        (ok true)
    )
)

;; Set commodity metadata
(define-public (set-commodity-metadata 
    (commodity (string-ascii 20))
    (description (string-ascii 200))
    (origin (string-ascii 50))
    (quality-certificate (string-ascii 100))
    (storage-location (string-ascii 100))
    (physical-backing uint))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (commodity-exists commodity) ERR_COMMODITY_NOT_FOUND)
        (asserts! (<= physical-backing u10000) ERR_INVALID_PARAMETERS) ;; Max 100% backing
        
        (map-set commodity-metadata commodity {
            description: description,
            origin: origin,
            quality-certificate: quality-certificate,
            storage-location: storage-location,
            expiry-date: none,
            physical-backing: physical-backing,
            reserve-audit-hash: none
        })
        (ok true)
    )
)

;; Toggle minting pause
(define-public (toggle-minting-pause)
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (var-set minting-paused (not (var-get minting-paused)))
        (ok (var-get minting-paused))
    )
)

;; Transfer admin rights
(define-public (transfer-admin (new-admin principal))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
        (var-set contract-admin new-admin)
        (ok new-admin)
    )
)

;; read-only functions

(define-read-only (get-balance (owner principal) (commodity (string-ascii 20)))
    (default-to u0 (map-get? token-balances (get-balance-key owner commodity)))
)

(define-read-only (get-allowance (owner principal) (spender principal) (commodity (string-ascii 20)))
    (default-to u0 (map-get? token-allowances (get-allowance-key owner spender commodity)))
)

(define-read-only (get-commodity-info (commodity (string-ascii 20)))
    (map-get? commodities commodity)
)

(define-read-only (get-commodity-metadata (commodity (string-ascii 20)))
    (map-get? commodity-metadata commodity)
)

(define-read-only (get-commodity-stats (commodity (string-ascii 20)))
    (map-get? commodity-stats commodity)
)

(define-read-only (get-mint-history (mint-id uint))
    (map-get? minting-history mint-id)
)

(define-read-only (get-transfer-history (transfer-id uint))
    (map-get? transfer-history transfer-id)
)

(define-read-only (is-authorized-minter (commodity (string-ascii 20)) (minter principal))
    (default-to false (map-get? authorized-minters {commodity: commodity, minter: minter}))
)

(define-read-only (get-contract-info)
    {
        initialized: (var-get initialized),
        admin: (var-get contract-admin),
        minting-paused: (var-get minting-paused),
        total-commodities: (var-get total-commodities),
        total-value-locked: (var-get total-value-locked),
        next-commodity-id: (var-get next-commodity-id)
    }
)

(define-read-only (get-total-supply (commodity (string-ascii 20)))
    (match (map-get? commodities commodity)
        commodity-info (some (get total-supply commodity-info))
        none
    )
)

