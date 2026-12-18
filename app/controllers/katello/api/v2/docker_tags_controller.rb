module Katello
  class Api::V2::DockerTagsController < Api::V2::ApiController
    apipie_concern_subst(:a_resource => N_("a container tag"), :resource => "container_tags")
    include Katello::Concerns::Api::V2::RepositoryContentController
    include Katello::Concerns::Api::V2::ContainerContentDocumentation

    before_action :find_repositories, :only => [:auto_complete_name]
    before_action :find_optional_organization, :only => [:repositories, :index, :show, :auto_complete_search]

    api :GET, "/container_tags/auto_complete_name", N_("Complete container tag names")
    api :GET, "/docker_tags/auto_complete_name", N_("Use container_tags instead"), deprecated: true
    def auto_complete_name
      page_size = Katello::Concerns::FilteredAutoCompleteSearch::PAGE_SIZE
      tags = Katello::DockerMetaTag.in_repositories(@repositories)
      col = "#{Katello::DockerMetaTag.table_name}.name"
      tags = tags.where("#{col} ILIKE ?", "#{params[:term]}%").select(col).group(col).order(col).limit(page_size)
      render :json => tags.pluck(col)
    end

    def index
      if params[:grouped]
        # group docker tags by name, repo, and product
        repos = Repository.readable
        repos = repos.in_organization(@organization) if @organization
        collection = Katello::DockerMetaTag.in_repositories(repos, true)
        respond(:collection => scoped_search(collection, "name", "DESC"))
      else
        super
      end
    end

    api :GET, "/container_tags/:id/repositories", N_("List repositories for a container meta tag")
    api :GET, "/docker_tags/:id/repositories", N_("Use container_tags instead"), deprecated: true
    def repositories
      tag = DockerMetaTag.find(params[:id])

      if tag.repositories.size > 1 #pulp3
        repos = tag.repositories.readable.non_archived
        repos = repos.in_organization(@organization) if @organization
      else
        repos = []
        tag.related_tags.each do |related|
          related_repos = related.repositories.readable.non_archived
          related_repos = related_repos.in_organization(@organization) if @organization

          repos << related_repos
        end
        repos.flatten!
      end

      respond_with_template_collection('index', 'repositories', collection: full_result_response(repos))
    end

    private

    def custom_index_relation(collection)
      collection.includes(
        schema1: { docker_taggable: :docker_manifests },
        schema2: { docker_taggable: :docker_manifests }
      )
    end

    def find_repositories
      @repositories = Repository.readable.where(:id => params[:repoids])
    end

    def resource_class
      DockerMetaTag
    end
  end
end
