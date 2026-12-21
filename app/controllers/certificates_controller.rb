class CertificatesController < ApplicationController
  def index
    @certificates = Certificate.order(:name)
  end

  def show
    @certificate = Certificate.find(params[:id])
    respond_to do |format|
      format.html
      # Only the public certificate is ever downloadable.
      format.pem { send_data @certificate.certificate_pem, filename: "#{@certificate.name.parameterize}.pem", type: "application/x-pem-file" }
    end
  end

  def new
    @certificate = Certificate.new
  end

  def create
    @certificate = Certificate.from_pem(**certificate_params.to_h.symbolize_keys)
    if @certificate.save
      redirect_to @certificate, notice: "Certificate saved."
    else
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    Certificate.find(params[:id]).destroy
    redirect_to certificates_path, notice: "Certificate deleted."
  end

  private

  def certificate_params
    params.expect(certificate: %i[name certificate_pem private_key_pem])
  end
end
