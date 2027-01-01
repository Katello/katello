module Katello
  module Concerns
    # Apipie attaches each declaration to the following method. Delegate to
    # RepositoryContentController so the aliases share the original behavior.
    # rubocop:disable Lint/UselessMethodDefinition
    module Api::V2::ContainerContentDocumentation
      extend ActiveSupport::Concern
      extend ::Apipie::DSL::Concern

      api :GET, "/:resource", N_("List :resource")
      api :GET, "/repositories/:repository_id/:resource", N_("List :resource")
      api :GET, "/:resource_id", N_("Use :resource instead"), deprecated: true
      api :GET, "/repositories/:repository_id/:resource_id", N_("Use :resource instead"), deprecated: true
      param_group :content_index, Katello::Concerns::Api::V2::RepositoryContentController
      def index
        super
      end

      api :GET, "/:resource/:id", N_("Show :a_resource")
      api :GET, "/repositories/:repository_id/:resource/:id", N_("Show :a_resource")
      api :GET, "/:resource_id/:id", N_("Use :resource instead"), deprecated: true
      api :GET, "/repositories/:repository_id/:resource_id/:id", N_("Use :resource instead"), deprecated: true
      param_group :content_show, Katello::Concerns::Api::V2::RepositoryContentController
      def show
        super
      end

      api :GET, "/:resource/compare", N_("Compare :resource")
      api :GET, "/:resource_id/compare/", N_("Use :resource instead"), deprecated: true
      param_group :content_compare, Katello::Concerns::Api::V2::RepositoryContentController
      def compare
        super
      end

      api :GET, "/:resource/auto_complete_search", N_("Complete search terms for :resource")
      api :GET, "/:resource_id/auto_complete_search", N_("Use :resource instead"), deprecated: true
      def auto_complete_search
        super
      end
    end
    # rubocop:enable Lint/UselessMethodDefinition
  end
end
