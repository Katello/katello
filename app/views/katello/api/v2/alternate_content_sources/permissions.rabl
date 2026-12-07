collection @alternate_content_sources

if ::Foreman::Cast.to_bool(params.fetch(:include_permissions, false))
  user = User.current # current_user is not available here
  node do
    {
      :can_create => user.can?("create_alternate_content_sources"),
      :can_edit => user.can?("edit_alternate_content_sources"),
      :can_delete => user.can?("destroy_alternate_content_sources"),
      :can_view => user.can?("view_alternate_content_sources"),
    }
  end
end
