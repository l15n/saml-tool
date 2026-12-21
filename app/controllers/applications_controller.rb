class ApplicationsController < ApplicationController
  before_action :set_application, only: %i[show edit update destroy]

  def index
    @applications = Application.order(:name)
  end

  def show
  end

  def new
    @application = Application.new(acs_url: "")
  end

  def create
    @application = Application.new(application_params)
    if @application.save
      redirect_to @application, notice: "Application created."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
  end

  def update
    if @application.update(application_params)
      redirect_to @application, notice: "Application updated."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @application.destroy
    redirect_to applications_path, notice: "Application deleted."
  end

  private

  def set_application
    @application = Application.find_by!(slug: params[:slug])
  end

  def application_params
    params.expect(application: [ :slug, :name, :sp_entity_id, :acs_url, :default_relay_state, :idp_entity_id,
                                 :name_id_format, :validity_seconds, :skew_seconds, :authn_context,
                                 :sign_assertion, :sign_response, :signature_algorithm, :digest_algorithm,
                                 :signing_certificate_id, { certificate_ids: [] } ])
  end
end
