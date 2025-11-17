;; Ethereal Testament Protocol
;; Enables users to establish and manage posthumous asset distribution on the Stacks blockchain

;; Error codes
(define-constant ERR-FORBIDDEN-INVOCATION (err u100))
(define-constant ERR-TESTAMENT-PREEXISTS (err u101))
(define-constant ERR-TESTAMENT-ABSENT (err u102))
(define-constant ERR-INVALID-BENEFICIARY (err u103))
(define-constant ERR-TESTAMENT-CRYSTALLIZED (err u104))
(define-constant ERR-INADEQUATE-RESERVES (err u105))
(define-constant ERR-INVALID-CHRONOLOGY (err u106))
(define-constant ERR-VOID-APPORTIONMENT (err u107))
(define-constant ERR-INVALID-CUSTODIAN (err u108))
(define-constant ERR-INVALID-ARTIFACT-CATEGORY (err u109))
(define-constant ERR-INVALID-ANNOTATION (err u110))
(define-constant ERR-INVALID-DISTRIBUTION-QUANTUM (err u111))

;; Constants for validation
(define-constant RECOGNIZED-ARTIFACT-CATEGORIES (list 
    "STX"
    "BTC"
    "NFT"
    "DIGITAL-ASSET"
    "PHYSICAL-ASSET"
    "OTHER"
))

(define-constant APEX-DISTRIBUTION-QUANTUM u100)
(define-constant NADIR-DISTRIBUTION-QUANTUM u1)
(define-constant APEX-CHRONOLOGY-QUANTUM u31536000) ;; 365 days in seconds
(define-constant NADIR-CHRONOLOGY-QUANTUM u2592000) ;; 30 days in seconds

;; Data Maps
(define-map covenants
    principal
    {
        operative: bool,
        guardian: principal,
        penultimate-revision: uint,
        immutable: bool,
        cumulative-shares: uint
    }
)

(define-map recipients
    { covenant-originator: principal, recipient-principal: principal }
    {
        quantum: uint,
        resource-designation: (string-ascii 14),
        descriptor: (optional (string-utf8 256))
    }
)

(define-map existence-signals
    principal
    {
        penultimate-signal: uint,
        signal-periodicity: uint
    }
)

;; Define data variables
(define-data-var protocol-administrator principal tx-sender)
(define-data-var baseline-signal-periodicity uint NADIR-CHRONOLOGY-QUANTUM)
(define-data-var ceiling-signal-periodicity uint APEX-CHRONOLOGY-QUANTUM)

;; Private validation functions
(define-private (verify-descriptor (payload (optional (string-utf8 256))))
    (match payload
        descriptor-content (and 
            (is-some payload)
            (< (len descriptor-content) u256)
            (> (len descriptor-content) u0)
            (not (is-eq descriptor-content u""))
        )
        true
    )
)

(define-private (verify-resource-designation (resource-designation (string-ascii 14)))
    (and
        (not (is-eq resource-designation ""))
        (is-some (index-of RECOGNIZED-ARTIFACT-CATEGORIES resource-designation))
    )
)

(define-private (verify-distribution-quantum (quantum uint))
    (and 
        (>= quantum NADIR-DISTRIBUTION-QUANTUM)
        (<= quantum APEX-DISTRIBUTION-QUANTUM)
    )
)

(define-private (verify-signal-periodicity (periodicity uint))
    (and 
        (>= periodicity NADIR-CHRONOLOGY-QUANTUM)
        (<= periodicity APEX-CHRONOLOGY-QUANTUM)
        (> periodicity u0)
    )
)

(define-private (cleanse-string (raw-input (string-utf8 256)))
    (let 
        (
            (fallback-value u"INVALID")
        )
        (if (> (len raw-input) u0)
            raw-input
            fallback-value
        )
    )
)

(define-private (cleanse-periodicity (periodicity uint))
    (if (and (>= periodicity NADIR-CHRONOLOGY-QUANTUM) (<= periodicity APEX-CHRONOLOGY-QUANTUM))
        periodicity
        NADIR-CHRONOLOGY-QUANTUM
    )
)

(define-private (cleanse-quantum (quantum uint))
    (if (and (>= quantum NADIR-DISTRIBUTION-QUANTUM) (<= quantum APEX-DISTRIBUTION-QUANTUM))
        quantum
        NADIR-DISTRIBUTION-QUANTUM
    )
)

;; Public functions

;; Initialize a new testament
(define-public (forge-covenant (guardian principal))
    (let
        (
            (originator tx-sender)
        )
        (asserts! (not (is-eq guardian originator)) ERR-INVALID-CUSTODIAN)
        (asserts! (is-none (map-get? covenants originator)) ERR-TESTAMENT-PREEXISTS)
        (ok (map-set covenants
            originator
            {
                operative: true,
                guardian: guardian,
                penultimate-revision: block-height,
                immutable: false,
                cumulative-shares: u0
            }
        ))
    )
)

;; Add or update beneficiary with improved input validation
(define-public (inscribe-recipient (recipient-principal principal) (quantum uint) (resource-designation (string-ascii 14)) (descriptor (optional (string-utf8 256))))
    (let
        (
            (originator tx-sender)
            (covenant-record (unwrap! (map-get? covenants originator) ERR-TESTAMENT-ABSENT))
            (extant-recipient-record (map-get? recipients { covenant-originator: originator, recipient-principal: recipient-principal }))
            (extant-quantum (default-to u0 (get quantum extant-recipient-record)))
            (refined-quantum (cleanse-quantum quantum))
            (quantum-validity (verify-distribution-quantum refined-quantum))
        )
        (asserts! (not (is-eq recipient-principal originator)) ERR-INVALID-BENEFICIARY)
        (asserts! (not (get immutable covenant-record)) ERR-TESTAMENT-CRYSTALLIZED)
        (asserts! quantum-validity ERR-VOID-APPORTIONMENT)
        (asserts! (verify-resource-designation resource-designation) ERR-INVALID-ARTIFACT-CATEGORY)
        (asserts! (verify-descriptor descriptor) ERR-INVALID-ANNOTATION)
        (asserts! (<= (- (+ (get cumulative-shares covenant-record) refined-quantum) extant-quantum) APEX-DISTRIBUTION-QUANTUM) ERR-INVALID-DISTRIBUTION-QUANTUM)
        
        ;; Update total distributions in testament
        (map-set covenants
            originator
            (merge covenant-record { 
                cumulative-shares: (- (+ (get cumulative-shares covenant-record) refined-quantum) extant-quantum), 
                penultimate-revision: block-height 
            })
        )
        
        ;; Set beneficiary data
        (ok (map-set recipients
            { covenant-originator: originator, recipient-principal: recipient-principal }
            {
                quantum: refined-quantum,
                resource-designation: resource-designation,
                descriptor: descriptor
            }
        ))
    )
)

;; Update vitality status with improved period validation
(define-public (broadcast-signal (discretionary-periodicity (optional uint)))
    (let
        (
            (originator tx-sender)
            (contemporary-marker block-height)
            (unrefined-periodicity (match discretionary-periodicity
                periodicity periodicity
                (var-get baseline-signal-periodicity)
            ))
            (refined-periodicity (cleanse-periodicity unrefined-periodicity))
        )
        (asserts! (verify-signal-periodicity refined-periodicity) ERR-INVALID-CHRONOLOGY)
        
        (ok (map-set existence-signals
            originator
            {
                penultimate-signal: contemporary-marker,
                signal-periodicity: refined-periodicity
            }
        ))
    )
)

;; Execute testament
(define-public (petrify-covenant (covenant-originator principal))
    (let
        (
            (invoker tx-sender)
            (covenant-record (unwrap! (map-get? covenants covenant-originator) ERR-TESTAMENT-ABSENT))
            (existence-record (unwrap! (map-get? existence-signals covenant-originator) ERR-TESTAMENT-ABSENT))
        )
        (asserts! (is-eq invoker (get guardian covenant-record)) ERR-FORBIDDEN-INVOCATION)
        (asserts! (get operative covenant-record) ERR-FORBIDDEN-INVOCATION)
        (asserts! (not (get immutable covenant-record)) ERR-TESTAMENT-CRYSTALLIZED)
        (asserts! (> block-height (+ (get penultimate-signal existence-record) (get signal-periodicity existence-record))) ERR-FORBIDDEN-INVOCATION)
        (asserts! (> (get cumulative-shares covenant-record) u0) ERR-INVALID-BENEFICIARY)
        
        (ok (map-set covenants
            covenant-originator
            (merge covenant-record { 
                immutable: true,
                operative: false,
                penultimate-revision: block-height 
            })
        ))
    )
)

;; Deactivate testament
(define-public (suspend-covenant)
    (let
        (
            (originator tx-sender)
            (covenant-record (unwrap! (map-get? covenants originator) ERR-TESTAMENT-ABSENT))
        )
        (asserts! (not (get immutable covenant-record)) ERR-TESTAMENT-CRYSTALLIZED)
        (ok (map-set covenants
            originator
            (merge covenant-record { 
                operative: false,
                penultimate-revision: block-height 
            })
        ))
    )
)

;; Update custodian
(define-public (transfer-guardianship (successor-guardian principal))
    (let
        (
            (originator tx-sender)
            (covenant-record (unwrap! (map-get? covenants originator) ERR-TESTAMENT-ABSENT))
        )
        (asserts! (not (is-eq successor-guardian originator)) ERR-INVALID-CUSTODIAN)
        (asserts! (not (get immutable covenant-record)) ERR-TESTAMENT-CRYSTALLIZED)
        (ok (map-set covenants
            originator
            (merge covenant-record { 
                guardian: successor-guardian,
                penultimate-revision: block-height 
            })
        ))
    )
)

;; Read-only functions

;; Get testament details
(define-read-only (fetch-covenant (originator principal))
    (map-get? covenants originator)
)

;; Get beneficiary details
(define-read-only (fetch-recipient (covenant-originator principal) (recipient-principal principal))
    (map-get? recipients { covenant-originator: covenant-originator, recipient-principal: recipient-principal })
)

;; Check if testament is active
(define-read-only (covenant-operational-status (originator principal))
    (match (map-get? covenants originator)
        covenant-record (and (get operative covenant-record) (not (get immutable covenant-record)))
        false
    )
)

;; Get vitality status
(define-read-only (fetch-existence-status (originator principal))
    (map-get? existence-signals originator)
)

;; Get valid artifact categories
(define-read-only (fetch-recognized-categories)
    RECOGNIZED-ARTIFACT-CATEGORIES
)

;; Calculate time since last pulse
(define-private (interval-since-penultimate-signal (originator principal))
    (match (map-get? existence-signals originator)
        existence-record (- block-height (get penultimate-signal existence-record))
        u0
    )
)