module Katello
  class ContentIndex < Katello::Model
    # Repositories holding the same Pulp version share one index, which is never
    # mutated while another repository references it.
    has_many :content_index_rpms, :dependent => :delete_all, :inverse_of => :content_index
    has_many :content_index_errata, :dependent => :delete_all, :inverse_of => :content_index
    has_many :content_index_srpms, :dependent => :delete_all, :inverse_of => :content_index
    has_many :content_index_module_streams, :dependent => :delete_all, :inverse_of => :content_index
    has_many :content_index_debs, :dependent => :delete_all, :inverse_of => :content_index
    has_many :content_index_file_units, :dependent => :delete_all, :inverse_of => :content_index
    has_many :content_index_package_groups, :dependent => :delete_all, :inverse_of => :content_index
    has_many :content_index_ansible_collections, :dependent => :delete_all, :inverse_of => :content_index
    has_many :content_index_generic_content_units, :dependent => :delete_all, :inverse_of => :content_index

    has_many :repositories, :class_name => 'Katello::Repository', :inverse_of => :content_index, :dependent => :nullify

    validates :version_href, :presence => true, :uniqueness => true

    def self.for_version(version_href)
      # A savepoint keeps the enclosing transaction usable when a competing insert
      # loses the race and PostgreSQL aborts the statement.
      transaction(:requires_new => true) { find_or_create_by!(:version_href => version_href) }
    rescue ActiveRecord::RecordNotUnique
      find_by!(:version_href => version_href)
    rescue ActiveRecord::RecordInvalid => e
      # The uniqueness validator raises this when the competing row was already
      # visible; any other validation failure is real.
      raise unless e.record.is_a?(ContentIndex) && e.record.errors.of_kind?(:version_href, :taken)

      find_by!(:version_href => version_href)
    end

    # GC can reclaim an unshared index between the lookup and the lock. Retry only when
    # the row disappears before the block runs; errors raised inside the block propagate.
    def self.with_version_lock(version_href, attempts: 3)
      tries = 0
      begin
        entered = false
        index = for_version(version_href)
        index.with_lock do
          entered = true
          yield index
        end
      rescue ActiveRecord::RecordNotFound
        raise if entered || (tries += 1) >= attempts
        retry
      end
    end

    # Copy-on-write: nobody but this repository may depend on the index rows.
    def private_to?(repository)
      repositories.where.not(:id => repository).none?
    end

    # NOT IN over a subquery with NULLs matches nothing, so ask with NOT EXISTS.
    def self.orphaned
      where.missing(:repositories)
    end
  end
end
