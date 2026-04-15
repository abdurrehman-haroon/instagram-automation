class HandoffMailer < ApplicationMailer
  def buyer_handoff
    @conversation = params.fetch(:conversation)
    @summary = params.fetch(:summary)

    customer_name = @summary.dig("customer", "display_name").presence || @summary.dig("customer", "ig_scoped_user_id") || "customer"
    mail(
      to: params.fetch(:recipient),
      subject: "Instagram buyer handoff: #{customer_name}"
    )
  end
end
