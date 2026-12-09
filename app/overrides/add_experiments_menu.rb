Deface::Override.new(
  virtual_path: 'spree/admin/shared/_main_menu',
  name: 'add_experiments_menu',
  insert_bottom: 'nav',
  text: <<~ERB
    <% if can? :admin, Spree::Experiment %>
      <ul class="nav nav-sidebar border-bottom" id="sidebarExperiments">
        <%= tab :experiments, :audiences, icon: 'report.svg', url: spree.admin_experiments_path %>
      </ul>
    <% end %>
  ERB
)
