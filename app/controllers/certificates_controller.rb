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

  def new_generated
    @certificate = Certificate.new
  end

  def generate
    attrs = generate_params
    @certificate = Certificate.generate(
      name: attrs[:name], common_name: attrs[:common_name],
      not_before: parse_date(attrs[:not_before]) || Time.current - 1.day,
      not_after: parse_date(attrs[:not_after]) || Time.current + 1.year
    )
    if @certificate.save
      redirect_to @certificate, notice: "Certificate generated."
    else
      render :new_generated, status: :unprocessable_content
    end
  end

  def destroy
    Certificate.find(params[:id]).destroy
    redirect_to certificates_path, notice: "Certificate deleted."
  end

  private

  def generate_params
    params.expect(certificate: %i[name common_name not_before not_after])
  end

  def parse_date(value)
    Time.zone.parse(value.to_s) if value.present?
  rescue ArgumentError
    nil
  end

  def certificate_params
    params.expect(certificate: %i[name certificate_pem private_key_pem])
  end
end
