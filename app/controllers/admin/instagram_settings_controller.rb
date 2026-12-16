module Admin
  class InstagramSettingsController < BaseController
    def show
      @instagram_account = InstagramAccount.singleton
    end

    # Connects with a token created in the Meta dashboard, so no login setup is needed.
    def update
      token = params[:access_token].to_s.strip
      return redirect_to(admin_instagram_settings_path, alert: "Paste an access token first.") if token.blank?

      redirect_to admin_instagram_settings_path, connection_flash(Meta::ConnectAccount.new(access_token: token).call)
    rescue Meta::ConnectAccount::Error, MetaGraph::Error => e
      redirect_to admin_instagram_settings_path, alert: "Could not connect: #{e.message}"
    end

    # Erases the stored connection. Conversations and the admin login are kept.
    def destroy
      InstagramAccount.singleton.disconnect!
      redirect_to admin_instagram_settings_path, notice: "Instagram disconnected. Automation has stopped."
    end
  end
end
