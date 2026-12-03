class AddUniqueIndexToKatelloHostQueueElements < ActiveRecord::Migration[7.0]
  def up
    # Keeps each host's oldest row. A self-join stays fast on a large queue, where NOT IN can't hash its subquery.
    execute <<~SQL
      DELETE FROM katello_host_queue_elements newer
        USING katello_host_queue_elements older
        WHERE newer.host_id = older.host_id AND newer.id > older.id
    SQL
    add_index :katello_host_queue_elements, :host_id, unique: true
  end

  def down
    remove_index :katello_host_queue_elements, :host_id
  end
end
