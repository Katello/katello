class AddCapsuleSyncVersionIndex < ActiveRecord::Migration[6.1]
  disable_ddl_transaction!

  def up
    add_index :katello_repositories, :version_href,
              :name => 'index_katello_repositories_on_version_href',
              :algorithm => :concurrently, :if_not_exists => true
  end

  def down
    remove_index :katello_repositories,
                 :name => 'index_katello_repositories_on_version_href',
                 :algorithm => :concurrently, :if_exists => true
  end
end
