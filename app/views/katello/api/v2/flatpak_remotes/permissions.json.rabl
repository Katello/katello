collection @flatpak_remotes

if ::Foreman::Cast.to_bool(params.fetch(:include_permissions, false))
  user = User.current # current_user is not available here
  node do
    {
      :can_create => user.can?("create_flatpak_remotes"),
      :can_edit => user.can?("edit_flatpak_remotes"),
      :can_delete => user.can?("destroy_flatpak_remotes"),
      :can_view => user.can?("view_flatpak_remotes"),
      :can_mirror => user.can?("edit_products") && user.can?("view_products"),
    }
  end
end
