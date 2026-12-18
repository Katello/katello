module Katello
  module Applicability
    # Limits on the BulkGenerate tasks draining the applicable host queue
    module DrainPolicy
      MAX_TASKS = 3
      # Spreads task overhead over many batches without holding a hosts queue worker for long
      TIME_LIMIT = 5.minutes
      # How long a task started for less than a full batch waits before starting, so hosts queued meanwhile join it rather
      # than each starting a task. Dynflow checks for scheduled tasks every 15 seconds, so they may start later.
      COALESCE_DELAY = 10.seconds
      # Claimed hosts are queued again after this, in case releasing them failed. Well past how long one batch takes.
      CLAIM_EXPIRY = 15.minutes
      # Delays the successor of a task that failed, only hit transient errors, or never ran, so a lasting failure isn't
      # retried in a loop
      RETRY_DELAY = 1.minute
    end
  end
end
