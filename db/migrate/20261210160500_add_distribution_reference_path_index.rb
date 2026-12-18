class AddDistributionReferencePathIndex < ActiveRecord::Migration[6.1]
  disable_ddl_transaction!

  def up
    # Container path validation uses prefix LIKE, which needs text_pattern_ops.
    add_index :katello_distribution_references, :path,
              :name => 'index_katello_distribution_references_on_path',
              :opclass => :text_pattern_ops,
              :algorithm => :concurrently, :if_not_exists => true
  end

  def down
    remove_index :katello_distribution_references,
                 :name => 'index_katello_distribution_references_on_path',
                 :algorithm => :concurrently, :if_exists => true
  end
end
