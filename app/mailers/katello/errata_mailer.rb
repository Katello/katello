module Katello
  class ErrataMailer < ApplicationMailer
    helper :'katello/errata_mailer'

    def host_errata(options)
      user = ::User.find(options[:user])
      ::User.as(user.login) do
        @hosts = ::Host::Managed.authorized("view_hosts").reject do |host|
          !host.content_facet || host.content_facet.applicable_errata.empty?
        end

        set_locale_for(user) do
          mail(:to => user.mail, :subject => _("Host Errata Advisory"))
        end
      end
    end

    def sync_errata(options)
      user = options[:user]

      all_errata = options[:errata]
      @repo = options[:repo]
      @errata_counts = errata_counts(all_errata)
      @errata = all_errata.take(100).group_by(&:errata_type)

      set_locale_for(user) do
        mail(:to => user.mail, :subject => (_("Sync Summary for %s") % @repo.name))
      end
    end

    def promote_errata(options)
      user = options[:user]
      ::User.as(user.login) do
        @content_view = options[:content_view]
        @environment = options[:environment]
        @content_facets = Katello::Host::ContentFacet.with_content_views(@content_view).with_environments(@environment)
        @hosts = ::Host::Managed.authorized("view_hosts").where(:id => @content_facets.select(:host_id))
        result = get_host_counts_and_errata(@hosts)
        @host_counts = result[:host_counts]
        @errata = result[:errata]

        set_locale_for(user) do
          mail(:to => user.mail, :subject => (_("Promotion Summary for %{content_view}") % {:content_view => @content_view.name}))
        end
      end
    end

    private

    def get_host_counts_and_errata(hosts)
      counts = Hash.new { |k, v| k[v] = 0 }
      seen_errata_ids = Set.new
      Katello::Host::ContentFacet.where(host_id: hosts.select(:id)).find_each do |cf|
        errata = cf.installable_errata.select(:errata_id, :errata_type)
        [:security, :bugfix, :enhancement].each do |errata_type|
          if errata.where(errata_type: errata_type).any?
            counts[errata_type] += 1
          end
        end
        seen_errata_ids.merge(errata.all.map(&:errata_id))
      end
      unique_errata = Katello::Erratum.where(errata_id: seen_errata_ids).distinct
      return {host_counts: counts, errata: unique_errata}
    end

    def errata_counts(errata)
      counts = {:total => errata.count}
      counts.merge([:security, :bugfix, :enhancement].index_with do |errata_type|
        errata.send(errata_type).count
      end)
    end
  end
end
