class AddUniqueIndexAndClaimsToKatelloHostQueueElements < ActiveRecord::Migration[7.0]
  def up
    # Keeps each host's oldest row. Numbering each host's rows takes one sort, where joining the table to itself pairs
    # every duplicate with every older one.
    execute <<~SQL
      DELETE FROM katello_host_queue_elements
        WHERE id IN (
          SELECT id FROM (
            SELECT id, row_number() OVER (PARTITION BY host_id ORDER BY id) AS position
              FROM katello_host_queue_elements
          ) numbered
          WHERE position > 1
        )
    SQL
    change_table :katello_host_queue_elements, bulk: true do |t|
      t.index :host_id, unique: true
      t.string :claimed_by
      t.datetime :claimed_at
      t.boolean :requeued, default: false, null: false
    end
  end

  def down
    change_table :katello_host_queue_elements, bulk: true do |t|
      t.remove_index :host_id
      t.remove :claimed_by, :claimed_at, :requeued
    end
  end
end
