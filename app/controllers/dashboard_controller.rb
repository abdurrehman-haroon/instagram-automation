class DashboardController < ApplicationController
  def show
    @instagram_account = InstagramAccount.singleton
  end
end
