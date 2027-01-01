class ProjectsController < ApplicationController
  include RolesHelper
  include ProjectRolesConcern
  include Versionable

  before_action :authenticate_user!
  before_action :get_project, only: [ :show, :edit, :update, :destroy, :show_version, :restore_version ]
  before_action :set_project, only: :set
  before_action :set_swatch, only: [ :index, :show, :select ]
  before_action :ensure_html_format, except: [ :show ]
  # GET /projects or /projects.json
  def index
    authorize Project
    @q = policy_scope(Project).ransack(params[:q])
    @pagy, @projects = pagy(@q.result.ordered)
    # Permissions do not change for delete
    @can_delete = policy(Project).destroy?
  end

  # GET /projects/1 or /projects/1.json
  def show
    authorize @project
    @neighbours = Navigator.new(scope: @scope, record: @project).neighbours
    @versions = @project.version_history
    setup_user_roles
  end

  # GET /projects/new
  def new
    @project = Project.new
    authorize @project
    setup_form
  end

  # POST /projects
  def create
    @project = Project.new(resource_params)
    authorize @project

    if @project.save
      flash[:success] = I18n.t('flash.create.notice', resource_name: I18n.t('activerecord.models.project', count: 1))
      redirect_to @project
    else
      flash.now[:alert] = I18n.t('flash.create.alert', resource_name: I18n.t('activerecord.models.project', count: 1))
      setup_form
      render :new, status: :unprocessable_content
    end
  end

  # GET /projects/1/edit
  def edit
    authorize @project
    setup_form
    # Set up role assignment form if user has permission
    if policy(@project).edit?
      setup_role_assignment(@project)
      @role_return_path = edit_project_path(@project)
    end
  end

  # PATCH/PUT /projects/1
  def update
    authorize @project
    
    if @project.update(resource_params)
      flash[:success] = I18n.t('flash.update.notice', resource_name: I18n.t('activerecord.models.project', count: 1))
      redirect_to @project
    else
      setup_role_assignment(@project)
      flash.now[:alert] = I18n.t('flash.update.alert', resource_name: I18n.t('activerecord.models.project', count: 1))
      setup_form
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /projects/1
  def destroy
    authorize @project
    
    if @project.destroy
        flash[:success] = I18n.t('flash.destroy.notice', resource_name: I18n.t('activerecord.models.project', count: 1))
        redirect_to projects_url
    else
        flash.now[:danger] = I18n.t('flash.destroy.alert', resource_name: I18n.t('activerecord.models.project', count: 1))
        redirect_to projects_url
    end
  end

  # Select and set actions are used to set the persistent current project for the session.
  # Select action shows the list of projects to choose from.
  # Set action sets the current project for the session.
  # GET /projects/select
  def select
    @options = policy_scope(Project).order(:code)
  end

  # POST /projects/set
  def set
    if @project
      # Set the project in both cookie (signed for security) and session
      set_current_project(@project)
      saved_path = stored_location_for_project
      # Clear any stored location for project to prevent redirect loops
      clear_stored_location_for_project
      flash[:success] = I18n.t('projects.selected', code: @project.code)
      redirect_to saved_path || project_path(@project)
    else
      # If invalid project is selected
      redirect_to select_projects_path,
                  alert: I18n.t('projects.invalid_selection')
    end
  end

  private

    def versioned_record
      @project
    end

    def resource_var_name
      "@project"
    end

    def additional_history_setup
      setup_user_roles
    end

    def get_project
      @project = policy_scope(Project).find_by(id: params[:id])
      raise ApplicationController::ConflictError, :out_of_scope if @project.nil?
      @scope = policy_scope(Project)
    end

    # Same as get_project but doesn't raise an error, just passes nil project.
    def set_project
      @project = policy_scope(Project).find_by(id: params[:project_id])
    end

    def ensure_html_format
      return if request.format.html?
      head :not_acceptable
    end

    def setup_form
      set_swatch
      @swatches = policy_scope(Swatch)
    end

    def set_swatch
      @swatch = @project&.swatch || Project.swatch || Swatch.find_by(name: 'app_theme')
    end

    def setup_user_roles
      @users = users_with_project_roles(@project)
    end
    
    # Only allow a list of trusted parameters through.
    # code is read-only once created (see Project), so it's permitted on create only.
    def resource_params
      permitted = [:title, :description, :swatch_id, { discipline_codes: [] }, :frequency,
                   :label_separator, :tag_prefix_separator, :tag_suffix_separator, :tag_serial_digits]
      permitted.unshift(:code) if action_name == "create"
      params.require(:project).permit(*permitted)
    end
end
