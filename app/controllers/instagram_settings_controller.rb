class InstagramSettingsController < ApplicationController
  def show
    @instagram_account = InstagramAccount.singleton
  end
end
