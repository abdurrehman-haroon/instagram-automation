class TeamAlertMailer < ApplicationMailer
  before_action :set_conversation, only: %i[reply_failed customer_waiting]

  def reply_failed
    @error_message = params.fetch(:error_message)
    mail(to: params.fetch(:recipient), subject: "Bot could not reply to #{@customer}")
  end

  def customer_waiting
    mail(to: params.fetch(:recipient), subject: "#{@customer} is still waiting for a reply")
  end

  def connection_problem
    @problem = params.fetch(:problem)
    mail(to: params.fetch(:recipient), subject: "Instagram connection needs attention")
  end

  private

  def set_conversation
    @conversation = params.fetch(:conversation)
    @customer = @conversation.title
    @latest_message = @conversation.latest_customer_message
  end
end
