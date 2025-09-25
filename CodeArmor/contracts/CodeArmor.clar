;; CodeArmor - Smart Contract Protection and Analysis Platform
;; A decentralized protection and analysis platform for Clarity smart contracts

;; Constants
(define-constant PLATFORM_SUPERVISOR tx-sender)
(define-constant ERR_PERMISSION_DENIED (err u100))
(define-constant ERR_DATA_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_REGISTERED (err u102))
(define-constant ERR_INVALID_ANALYST (err u103))

;; Data Variables
(define-data-var analysis-counter uint u0)
(define-data-var analysis-fee uint u1000000) ;; 1 STX in microSTX

;; Data Maps
(define-map contract-protections
    { protection-id: uint }
    {
        protected-contract: principal,
        protection-analyst: principal,
        protection-timestamp: uint,
        security-rating: uint,
        issues-identified: uint,
        protection-report-hash: (string-ascii 64),
        is-expert-verified: bool
    }
)

(define-map certified-analysts
    { analyst-address: principal }
    {
        expertise-level: uint,
        protection-count: uint,
        verified-protections: uint,
        analyst-status: bool
    }
)

(define-map contract-protection-registry
    { protected-contract: principal }
    {
        current-protection-id: uint,
        protection-history: uint,
        optimal-security-rating: uint
    }
)

;; Authorization map for expert verifiers
(define-map expert-verifiers principal bool)

;; Public Functions

;; Register a new protection analyst
(define-public (register-protection-analyst)
    (let ((caller tx-sender))
        (asserts! (is-none (map-get? certified-analysts { analyst-address: caller })) ERR_ALREADY_REGISTERED)
        (map-set certified-analysts 
            { analyst-address: caller }
            {
                expertise-level: u0,
                protection-count: u0,
                verified-protections: u0,
                analyst-status: true
            }
        )
        (ok true)
    )
)

;; Submit a contract protection analysis
(define-public (submit-protection-analysis (protected-contract principal) (security-rating uint) (issues-identified uint) (protection-report-hash (string-ascii 64)))
    (let (
        (caller tx-sender)
        (new-protection-id (+ (var-get analysis-counter) u1))
        (analyst-profile (unwrap! (map-get? certified-analysts { analyst-address: caller }) ERR_INVALID_ANALYST))
    )
        ;; Ensure analyst is registered and active
        (asserts! (get analyst-status analyst-profile) ERR_INVALID_ANALYST)
        
        ;; Pay analysis fee
        (try! (stx-transfer? (var-get analysis-fee) caller PLATFORM_SUPERVISOR))
        
        ;; Create protection record
        (map-set contract-protections
            { protection-id: new-protection-id }
            {
                protected-contract: protected-contract,
                protection-analyst: caller,
                protection-timestamp: stacks-block-height,
                security-rating: security-rating,
                issues-identified: issues-identified,
                protection-report-hash: protection-report-hash,
                is-expert-verified: false
            }
        )
        
        ;; Update analyst statistics
        (map-set certified-analysts
            { analyst-address: caller }
            (merge analyst-profile { protection-count: (+ (get protection-count analyst-profile) u1) })
        )
        
        ;; Update contract protection tracking
        (let ((registry-data (default-to 
                { current-protection-id: u0, protection-history: u0, optimal-security-rating: u100 }
                (map-get? contract-protection-registry { protected-contract: protected-contract })
            )))
            (map-set contract-protection-registry
                { protected-contract: protected-contract }
                {
                    current-protection-id: new-protection-id,
                    protection-history: (+ (get protection-history registry-data) u1),
                    optimal-security-rating: (if (< security-rating (get optimal-security-rating registry-data)) 
                                   security-rating 
                                   (get optimal-security-rating registry-data))
                }
            )
        )
        
        ;; Update analysis counter
        (var-set analysis-counter new-protection-id)
        
        (ok new-protection-id)
    )
)

;; Expert verification of protection analysis (only expert verifiers can verify others' work)
(define-public (expert-verify-protection (protection-id uint))
    (let (
        (caller tx-sender)
        (protection-record (unwrap! (map-get? contract-protections { protection-id: protection-id }) ERR_DATA_NOT_FOUND))
        (original-analyst (get protection-analyst protection-record))
    )
        ;; Ensure caller is expert and not verifying their own work
        (asserts! (default-to false (map-get? expert-verifiers caller)) ERR_PERMISSION_DENIED)
        (asserts! (not (is-eq caller original-analyst)) ERR_PERMISSION_DENIED)
        
        ;; Mark protection as expert verified
        (map-set contract-protections
            { protection-id: protection-id }
            (merge protection-record { is-expert-verified: true })
        )
        
        ;; Update original analyst's expertise level
        (let ((analyst-profile (unwrap! (map-get? certified-analysts { analyst-address: original-analyst }) ERR_DATA_NOT_FOUND)))
            (map-set certified-analysts
                { analyst-address: original-analyst }
                (merge analyst-profile { 
                    verified-protections: (+ (get verified-protections analyst-profile) u1),
                    expertise-level: (+ (get expertise-level analyst-profile) u10)
                })
            )
        )
        
        (ok true)
    )
)

;; Admin function to authorize expert verifiers
(define-public (authorize-expert-verifier (expert principal))
    (begin
        (asserts! (is-eq tx-sender PLATFORM_SUPERVISOR) ERR_PERMISSION_DENIED)
        (map-set expert-verifiers expert true)
        (ok true)
    )
)

;; Admin function to set analysis fee
(define-public (modify-analysis-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender PLATFORM_SUPERVISOR) ERR_PERMISSION_DENIED)
        (var-set analysis-fee new-fee)
        (ok true)
    )
)

;; Read-only Functions

;; Get protection details
(define-read-only (get-protection-details (protection-id uint))
    (map-get? contract-protections { protection-id: protection-id })
)

;; Get analyst details
(define-read-only (get-analyst-profile (analyst-address principal))
    (map-get? certified-analysts { analyst-address: analyst-address })
)

;; Get contract protection summary
(define-read-only (get-contract-protection-summary (protected-contract principal))
    (map-get? contract-protection-registry { protected-contract: protected-contract })
)

;; Get latest protection for a contract
(define-read-only (get-current-contract-protection (protected-contract principal))
    (let ((registry-data (map-get? contract-protection-registry { protected-contract: protected-contract })))
        (match registry-data
            summary (map-get? contract-protections { protection-id: (get current-protection-id summary) })
            none
        )
    )
)

;; Get current analysis counter
(define-read-only (get-protection-analysis-count)
    (var-get analysis-counter)
)

;; Get analysis fee
(define-read-only (get-analysis-fee)
    (var-get analysis-fee)
)

;; Check if verifier is expert
(define-read-only (is-expert-verifier (expert principal))
    (default-to false (map-get? expert-verifiers expert))
)