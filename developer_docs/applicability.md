# Host Applicability

Applicability is the content a host could update to: the errata, packages and module streams in its bound repositories that are newer than what it has installed. Katello calculates it in the background and stores the results, so the UI, the API and host statuses can read them without recalculating.

For general context, see [Architecture & Setup](./architecture.md).

## How it works

```mermaid
flowchart LR
    triggers[Profile uploads<br/>Regenerate API<br/>Repository content changes] -->|queue hosts| queue[(Host queue)]
    triggers -->|start tasks if needed| tasks[BulkGenerate tasks]
    tasks -->|take batches| queue
    tasks -->|when stopping, start a successor if needed| tasks
```

Hosts that need calculating are put in a queue. A few long-running tasks take hosts from it in batches and calculate them. There's no scheduler or daemon. Tasks are started:
- by whatever queued the hosts;
- by a task when it stops, if hosts remain;
- when Dynflow starts, for hosts left queued across a restart.

## When hosts are queued

- **Profile uploads.** A host reports its installed packages, enabled repositories or module streams.
- **The regenerate applicability API** for a single host.
- **Repository content changes.** After a sync, upload, content removal or similar change, every host bound to the changed repository is queued.

Applicability is calculated against the Library versions of a host's repositories. Publishing or promoting a content view doesn't change it; only a change to Library content does.

Hosts must be queued outside a database transaction. Otherwise a task could look at the queue before the hosts are committed, find nothing, and stop, leaving them waiting.

## The queue

Each host appears in the queue at most once. Queuing a host that's already waiting leaves it in its place.

A host stays in the queue until it has been calculated. While a task works on a host, the task **claims** it rather than removing it:
- **Calculated:** the host leaves the queue.
- **Queued again meanwhile,** for example by a new upload: it stays and is calculated again, so no change is missed.
- **Task stops unexpectedly:** its hosts are released when it stops. If releasing them fails, the claim expires after a while, and tasks are dispatched for them then.

Tasks take different hosts without waiting on each other.

## Draining tasks

At most a few tasks drain the queue at once (`MAX_TASKS`, 3).

**Starting.** When hosts are queued, the system checks how many tasks are already in flight, and starts more only if the queue holds work they don't cover.
- **A full batch or more:** tasks start right away.
- **Less than a batch,** typically a single upload on a quiet system: one task is scheduled to start a few seconds later. Uploads that arrive meanwhile join it instead of starting their own tasks.

**Running.** A task takes a batch, calculates each host, and repeats until the queue is empty or a time limit passes (`TIME_LIMIT`, 5 minutes). The time limit keeps one task from occupying a hosts-queue worker for long after a large sync.

**Stopping.** When a task stops, it releases any hosts it still holds and starts a successor if hosts remain. This is how work continues past the time limit, and how hosts queued while a task was finishing get picked up. The successor is delayed by a minute if the task failed as a whole, for example on a database timeout, calculated nothing because every host it took hit a transient error, or never ran, for example because it was cancelled. A lasting failure therefore retries about once a minute rather than in a tight loop.

**Errors for single hosts** don't stop the task:

| Error | What happens |
|---|---|
| Transient: deadlock, serialization failure, lock wait timeout, lost database connection | The host is retried by a later task |
| Anything else | The host is counted as failed and the task ends with a warning listing it |
| Host has no content facet | Skipped |

## Guarantees and trade-offs

- **No host is left waiting with no task to drain it,** provided it's queued outside a transaction. A task stops counting as in flight only once its stopped state is committed, and its stop hook checks the queue after that. So any host queued before another dispatch skipped starting a task (because this one was still running) is seen by the stop hook.
- **No queued host is lost** when a task is interrupted. Claims are released or expire.
- **Task starts aren't locked.** Two dispatches at the same moment can briefly start more than `MAX_TASKS` tasks. The extra tasks share the queue or find it empty and stop. The hosts-queue worker pool limits how many actually run.
- **A host is normally calculated by one task at a time.** If a task takes longer than the claim expiry over a single batch, another task can take the same hosts. One calculation could then partly overwrite the other, until the host's next calculation corrects it.

## Tuning

| Limit | Value | Purpose |
|---|---|---|
| Applicability Batch Size setting | 50 | Hosts a task takes at a time; also how much work the system thinks one task covers |
| `MAX_TASKS` | 3 | Tasks draining the queue at once |
| `TIME_LIMIT` | 5 minutes | How long a task drains before handing over to a successor |
| `COALESCE_DELAY` | 10 seconds | How long a task for less than a full batch waits to start. Dynflow checks scheduled tasks every 15 seconds, so it may start up to 15 seconds later |
| `CLAIM_EXPIRY` | 15 minutes | After this, hosts claimed by a task that failed to release them are queued again, and tasks are dispatched for them |
| `RETRY_DELAY` | 1 minute | Delay before a successor after a failure, a task that only hit transient errors, or a task that never ran |

The constants are in `Katello::Applicability::DrainPolicy`.

## Known limitations

- **Every Dynflow executor process checks the queue when it starts,** so a restart with a deep queue can briefly start more than `MAX_TASKS` tasks.
- **A host that always hits a transient error is retried about once a minute indefinitely.**
- **If dispatching for hosts whose claim couldn't be released fails too,** for example during a database outage, they wait until something else queues hosts or Dynflow restarts.
- **A host queued on a quiet system waits** 10 to 25 seconds before its task starts.
- **If starting tasks fails before any task is planned,** for example on a database error, the hosts wait until something else queues hosts. A task that fails planning is retried a minute later.

## Debugging

From the Rails console (`bundle exec rake console` in the Foreman directory):

```ruby
Katello::ApplicableHostQueue.queue_depth            # hosts waiting
Katello::Applicability::InFlightTasks.count         # tasks counted as in flight
Katello::Applicability::Dispatcher.dispatch         # start tasks if the queue needs them
Katello::Applicability.enqueue(Host.find_by(name: 'example.com').id)  # recalculate one host
Katello::HostQueueElement.where.not(claimed_by: nil)  # hosts claimed by a task (claimed_by is the task's external_id)
```

In the task list, search for `label = Actions::Katello::Applicability::Hosts::BulkGenerate`. A task's output shows how many hosts it calculated and which failed. Failures and transient errors are also logged with the host id.

## Where to look

- `app/services/katello/applicability.rb`: the entry point every trigger calls.
- `app/services/katello/applicable_host_queue.rb`: the queue.
- `app/services/katello/applicability/`: deciding when to start tasks, counting tasks in flight, the limits, and calculating one host.
- `app/lib/actions/katello/applicability/hosts/bulk_generate.rb`: the task.
- `app/lib/actions/katello/applicability/hosts/dispatch_after_claim_expiry.rb`: dispatches once unreleased claims expire.

The tests mirror these paths under `test/`. Every test stubs out starting tasks (`test/katello_test_helper.rb`), because in tests a task runs inside the code that starts it. Tests of task starting remove the stub.
