# G153 · 任务链赛季

Deploy `configs/chainseason.yaml` with the server binary and restart. Missing config disables only the monthly chain board, counting, and mail rewards; daily chain gameplay remains available. The leaderboard uses the existing `weekly_speed` ledger with event `chain`, month in Asia/Shanghai, and settles the prior month atomically with top-three system mail.
