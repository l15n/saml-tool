# Certificate rotation controls for one application.
class ApplicationCertificatesController < ApplicationController
  before_action :set_records

  def publish
    @application.published_certificates.find_or_create_by!(certificate: @certificate)
    redirect_back_to_application "#{@certificate.name} is now published in the metadata."
  end

  def unpublish
    @application.published_certificates.where(certificate: @certificate).destroy_all
    redirect_back_to_application "#{@certificate.name} is no longer published."
  end

  def sign
    if @application.update(signing_certificate: @certificate)
      redirect_back_to_application "Responses are now signed with #{@certificate.name}."
    else
      redirect_to application_path(@application.slug), alert: @application.errors.full_messages.to_sentence
    end
  end

  private

  def set_records
    @application = Application.find_by!(slug: params[:application_slug])
    @certificate = Certificate.find(params[:certificate_id])
  end

  def redirect_back_to_application(notice)
    redirect_to application_path(@application.slug, anchor: "rotation"), notice: notice
  end
end
