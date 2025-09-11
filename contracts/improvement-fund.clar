;; Tokenized Neighborhood Improvement Fund Contract
;; A comprehensive system for community-driven neighborhood development

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-FUND-NOT-FOUND (err u101))
(define-constant ERR-INSUFFICIENT-BALANCE (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u104))
(define-constant ERR-ALREADY-VOTED (err u105))
(define-constant ERR-VOTING-ENDED (err u106))
(define-constant ERR-INSUFFICIENT-VOTES (err u107))
(define-constant ERR-PROJECT-NOT-FOUND (err u108))
(define-constant ERR-MILESTONE-NOT-FOUND (err u109))
(define-constant ERR-ALREADY-COMPLETED (err u110))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Platform fee (1.5%)
(define-constant PLATFORM-FEE-RATE u150)
(define-constant BASIS-POINTS u10000)

;; Fund status constants
(define-constant FUND-STATUS-ACTIVE u0)
(define-constant FUND-STATUS-PAUSED u1)

;; Proposal status constants
(define-constant PROPOSAL-PENDING u0)
(define-constant PROPOSAL-APPROVED u1)
(define-constant PROPOSAL-REJECTED u2)
(define-constant PROPOSAL-COMPLETED u3)

;; Data structures
(define-map neighborhood-funds
  { fund-id: uint }
  {
    coordinator: principal,
    name: (string-ascii 100),
    location: (string-ascii 200),
    total-funds: uint,
    token-supply: uint,
    members-count: uint,
    proposals-count: uint,
    status: uint,
    governance-threshold: uint,
    created-at: uint
  })

(define-map fund-members
  { fund-id: uint, member: principal }
  {
    token-balance: uint,
    contributions: uint,
    reputation-score: uint,
    join-date: uint,
    last-activity: uint
  })

(define-map improvement-proposals
  { proposal-id: uint }
  {
    fund-id: uint,
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    budget-requested: uint,
    votes-for: uint,
    votes-against: uint,
    total-votes: uint,
    status: uint,
    voting-deadline: uint,
    created-at: uint
  })

(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  { vote: bool, weight: uint, timestamp: uint }
)

(define-map community-projects
  { project-id: uint }
  {
    proposal-id: uint,
    fund-id: uint,
    project-manager: principal,
    title: (string-ascii 100),
    total-budget: uint,
    funds-released: uint,
    completion-percentage: uint,
    milestones-completed: uint,
    total-milestones: uint,
    start-date: uint,
    target-completion: uint
  })

(define-map project-milestones
  { project-id: uint, milestone-id: uint }
  {
    title: (string-ascii 100),
    budget-allocation: uint,
    completion-date: (optional uint),
    verified: bool,
    community-approval: uint
  })

(define-map user-contributions
  { user: principal, fund-id: uint }
  {
    total-contributed: uint,
    tokens-earned: uint,
    participation-score: uint,
    project-involvement: uint
  })

;; Data variables
(define-data-var next-fund-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var next-project-id uint u1)
(define-data-var total-funds-created uint u0)
(define-data-var total-community-funds uint u0)
(define-data-var platform-revenue uint u0)

;; Read-only functions
(define-read-only (get-neighborhood-fund (fund-id uint))
  (map-get? neighborhood-funds { fund-id: fund-id }))

(define-read-only (get-fund-member (fund-id uint) (member principal))
  (map-get? fund-members { fund-id: fund-id, member: member }))

(define-read-only (get-improvement-proposal (proposal-id uint))
  (map-get? improvement-proposals { proposal-id: proposal-id }))

(define-read-only (get-community-project (project-id uint))
  (map-get? community-projects { project-id: project-id }))

(define-read-only (get-project-milestone (project-id uint) (milestone-id uint))
  (map-get? project-milestones { project-id: project-id, milestone-id: milestone-id }))

(define-read-only (get-platform-stats)
  {
    total-funds: (var-get total-funds-created),
    total-projects: (var-get next-project-id),
    total-community-funds: (var-get total-community-funds),
    platform-revenue: (var-get platform-revenue)
  })

(define-read-only (calculate-voting-power (fund-id uint) (member principal))
  (match (get-fund-member fund-id member)
    member-data (+ (get token-balance member-data) 
                   (/ (get reputation-score member-data) u10))
    u0))

;; Private functions
(define-private (create-member-if-new (fund-id uint) (member principal))
  (if (is-none (get-fund-member fund-id member))
    (map-set fund-members
      { fund-id: fund-id, member: member }
      {
        token-balance: u0,
        contributions: u0,
        reputation-score: u100,
        join-date: block-height,
        last-activity: block-height
      })
    false))

(define-private (update-member-activity (fund-id uint) (member principal))
  (match (get-fund-member fund-id member)
    member-data (map-set fund-members
                  { fund-id: fund-id, member: member }
                  (merge member-data { last-activity: block-height }))
    false))

;; Public functions
(define-public (create-neighborhood-fund
  (name (string-ascii 100))
  (location (string-ascii 200))
  (governance-threshold uint))
  (let ((fund-id (var-get next-fund-id)))
    (asserts! (> (len name) u0) ERR-INVALID-AMOUNT)
    (asserts! (> governance-threshold u0) ERR-INVALID-AMOUNT)
    
    (map-set neighborhood-funds
      { fund-id: fund-id }
      {
        coordinator: tx-sender,
        name: name,
        location: location,
        total-funds: u0,
        token-supply: u0,
        members-count: u0,
        proposals-count: u0,
        status: FUND-STATUS-ACTIVE,
        governance-threshold: governance-threshold,
        created-at: block-height
      })
    
    ;; Add coordinator as first member
    (create-member-if-new fund-id tx-sender)
    
    ;; Update fund members count
    (map-set neighborhood-funds
      { fund-id: fund-id }
      (merge (unwrap-panic (get-neighborhood-fund fund-id)) {
        members-count: u1
      }))
    
    (var-set next-fund-id (+ fund-id u1))
    (var-set total-funds-created (+ (var-get total-funds-created) u1))
    (ok fund-id)))

(define-public (contribute-to-fund (fund-id uint) (amount uint))
  (let ((fund-data (unwrap! (get-neighborhood-fund fund-id) ERR-FUND-NOT-FOUND))
        (platform-fee (/ (* amount PLATFORM-FEE-RATE) BASIS-POINTS))
        (net-contribution (- amount platform-fee)))
    
    (asserts! (is-eq (get status fund-data) FUND-STATUS-ACTIVE) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    ;; Transfer funds to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Create member if new
    (if (is-none (get-fund-member fund-id tx-sender))
      (begin
        (create-member-if-new fund-id tx-sender)
        (map-set neighborhood-funds
          { fund-id: fund-id }
          (merge fund-data { members-count: (+ (get members-count fund-data) u1) })))
      false)
    
    ;; Update member contribution and tokens
    (let ((member-data (unwrap! (get-fund-member fund-id tx-sender) ERR-NOT-AUTHORIZED))
          (new-tokens net-contribution)) ;; 1:1 contribution to token ratio
      
      (map-set fund-members
        { fund-id: fund-id, member: tx-sender }
        (merge member-data {
          token-balance: (+ (get token-balance member-data) new-tokens),
          contributions: (+ (get contributions member-data) net-contribution),
          reputation-score: (+ (get reputation-score member-data) u5)
        })))
    
    ;; Update fund totals
    (map-set neighborhood-funds
      { fund-id: fund-id }
      (merge fund-data {
        total-funds: (+ (get total-funds fund-data) net-contribution),
        token-supply: (+ (get token-supply fund-data) net-contribution)
      }))
    
    (var-set platform-revenue (+ (var-get platform-revenue) platform-fee))
    (var-set total-community-funds (+ (var-get total-community-funds) net-contribution))
    (ok true)))

(define-public (submit-improvement-proposal
  (fund-id uint)
  (title (string-ascii 100))
  (description (string-ascii 500))
  (budget-requested uint)
  (voting-period uint))
  (let ((fund-data (unwrap! (get-neighborhood-fund fund-id) ERR-FUND-NOT-FOUND))
        (member-data (unwrap! (get-fund-member fund-id tx-sender) ERR-NOT-AUTHORIZED))
        (proposal-id (var-get next-proposal-id)))
    
    (asserts! (>= (get token-balance member-data) (get governance-threshold fund-data)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len title) u0) ERR-INVALID-AMOUNT)
    (asserts! (> budget-requested u0) ERR-INVALID-AMOUNT)
    (asserts! (<= budget-requested (get total-funds fund-data)) ERR-INSUFFICIENT-BALANCE)
    
    (map-set improvement-proposals
      { proposal-id: proposal-id }
      {
        fund-id: fund-id,
        proposer: tx-sender,
        title: title,
        description: description,
        budget-requested: budget-requested,
        votes-for: u0,
        votes-against: u0,
        total-votes: u0,
        status: PROPOSAL-PENDING,
        voting-deadline: (+ block-height voting-period),
        created-at: block-height
      })
    
    ;; Update fund proposals count
    (map-set neighborhood-funds
      { fund-id: fund-id }
      (merge fund-data {
        proposals-count: (+ (get proposals-count fund-data) u1)
      }))
    
    ;; Update member activity
    (update-member-activity fund-id tx-sender)
    
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)))

(define-public (vote-on-proposal (proposal-id uint) (support bool))
  (let ((proposal-data (unwrap! (get-improvement-proposal proposal-id) ERR-PROPOSAL-NOT-FOUND))
        (voting-power (calculate-voting-power (get fund-id proposal-data) tx-sender)))
    
    (asserts! (is-eq (get status proposal-data) PROPOSAL-PENDING) ERR-NOT-AUTHORIZED)
    (asserts! (< block-height (get voting-deadline proposal-data)) ERR-VOTING-ENDED)
    (asserts! (> voting-power u0) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? proposal-votes { proposal-id: proposal-id, voter: tx-sender })) ERR-ALREADY-VOTED)
    
    ;; Record vote
    (map-set proposal-votes
      { proposal-id: proposal-id, voter: tx-sender }
      { vote: support, weight: voting-power, timestamp: block-height })
    
    ;; Update proposal vote counts
    (map-set improvement-proposals
      { proposal-id: proposal-id }
      (merge proposal-data {
        votes-for: (if support 
                      (+ (get votes-for proposal-data) voting-power)
                      (get votes-for proposal-data)),
        votes-against: (if support
                         (get votes-against proposal-data)
                         (+ (get votes-against proposal-data) voting-power)),
        total-votes: (+ (get total-votes proposal-data) voting-power)
      }))
    
    ;; Update member activity
    (update-member-activity (get fund-id proposal-data) tx-sender)
    (ok true)))

(define-public (execute-approved-proposal (proposal-id uint))
  (let ((proposal-data (unwrap! (get-improvement-proposal proposal-id) ERR-PROPOSAL-NOT-FOUND))
        (fund-data (unwrap! (get-neighborhood-fund (get fund-id proposal-data)) ERR-FUND-NOT-FOUND))
        (project-id (var-get next-project-id)))
    
    (asserts! (>= block-height (get voting-deadline proposal-data)) ERR-VOTING-ENDED)
    (asserts! (> (get votes-for proposal-data) (get votes-against proposal-data)) ERR-INSUFFICIENT-VOTES)
    (asserts! (is-eq (get status proposal-data) PROPOSAL-PENDING) ERR-ALREADY-COMPLETED)
    
    ;; Update proposal status
    (map-set improvement-proposals
      { proposal-id: proposal-id }
      (merge proposal-data { status: PROPOSAL-APPROVED }))
    
    ;; Create project
    (map-set community-projects
      { project-id: project-id }
      {
        proposal-id: proposal-id,
        fund-id: (get fund-id proposal-data),
        project-manager: (get proposer proposal-data),
        title: (get title proposal-data),
        total-budget: (get budget-requested proposal-data),
        funds-released: u0,
        completion-percentage: u0,
        milestones-completed: u0,
        total-milestones: u5,
        start-date: block-height,
        target-completion: (+ block-height u1000)
      })
    
    (var-set next-project-id (+ project-id u1))
    (ok project-id)))

(define-public (complete-project-milestone (project-id uint) (milestone-id uint))
  (let ((project-data (unwrap! (get-community-project project-id) ERR-PROJECT-NOT-FOUND))
        (milestone-data (unwrap! (get-project-milestone project-id milestone-id) ERR-MILESTONE-NOT-FOUND)))
    
    (asserts! (is-eq tx-sender (get project-manager project-data)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get verified milestone-data)) ERR-ALREADY-COMPLETED)
    
    ;; Mark milestone as completed
    (map-set project-milestones
      { project-id: project-id, milestone-id: milestone-id }
      (merge milestone-data {
        completion-date: (some block-height),
        verified: true,
        community-approval: u1
      }))
    
    ;; Update project progress
    (let ((new-milestones (+ (get milestones-completed project-data) u1))
          (new-percentage (/ (* new-milestones u100) (get total-milestones project-data))))
      
      (map-set community-projects
        { project-id: project-id }
        (merge project-data {
          milestones-completed: new-milestones,
          completion-percentage: new-percentage,
          funds-released: (+ (get funds-released project-data) (get budget-allocation milestone-data))
        })))
    
    (ok true)))

(define-public (reward-community-participation (fund-id uint) (member principal) (reward-amount uint))
  (let ((fund-data (unwrap! (get-neighborhood-fund fund-id) ERR-FUND-NOT-FOUND))
        (member-data (unwrap! (get-fund-member fund-id member) ERR-NOT-AUTHORIZED)))
    
    (asserts! (is-eq tx-sender (get coordinator fund-data)) ERR-NOT-AUTHORIZED)
    (asserts! (> reward-amount u0) ERR-INVALID-AMOUNT)
    
    ;; Update member rewards
    (map-set fund-members
      { fund-id: fund-id, member: member }
      (merge member-data {
        token-balance: (+ (get token-balance member-data) reward-amount),
        reputation-score: (+ (get reputation-score member-data) u10)
      }))
    
    ;; Update fund token supply
    (map-set neighborhood-funds
      { fund-id: fund-id }
      (merge fund-data {
        token-supply: (+ (get token-supply fund-data) reward-amount)
      }))
    
    (ok true)))

(define-public (get-fund-count)
  (ok (var-get next-fund-id)))

(define-public (get-proposal-count)
  (ok (var-get next-proposal-id)))

(define-public (get-project-count)
  (ok (var-get next-project-id)))
