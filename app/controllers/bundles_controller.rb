# Export and import of the shareable configuration bundle.
class BundlesController < ApplicationController
  def show
  end

  def export
    include_keys = params[:include_private_keys] == "1"
    send_data ConfigBundle.export_json(include_private_keys: include_keys),
              filename: "#{include_keys ? 'with-keys' : 'public'}.saml-tool.json", type: "application/json"
  end

  def import
    json = params[:file].respond_to?(:read) ? params[:file].read : params[:json].to_s
    if json.blank?
      redirect_to bundle_path, alert: "Choose a file or paste a bundle."
      return
    end

    result = ConfigBundle.import_json(json)
    flash[:notice] = "Imported. #{result.summary}."
    flash[:alert] = result.warnings.join(" ") if result.warnings.any?
    redirect_to bundle_path
  rescue ConfigBundle::Error => e
    redirect_to bundle_path, alert: "Import failed, nothing was changed: #{e.message}"
  end
end
