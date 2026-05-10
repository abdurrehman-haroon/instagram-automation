class HandoffMailer < ApplicationMailer
  def buyer_handoff
    @conversation = params.fetch(:conversation)
    @summary = params.fetch(:summary)

    customer_name = @summary.dig("customer", "display_name").presence || @summary.dig("customer", "ig_scoped_user_id") || "customer"
    conversation_id = @summary.dig("conversation", "id") || @conversation.id
    mail(
      to: params.fetch(:recipient),
      subject: "Buyer handoff ##{conversation_id}: #{customer_name}"
    )
  end

  def comment_handoff
    @comment = params.fetch(:comment)
    @summary = params.fetch(:summary)

    label = @summary["commenter_username"].presence || @summary["commenter_id"].presence || @comment.comment_id
    mail(
      to: params.fetch(:recipient),
      subject: "Comment handoff: #{label.to_s.start_with?('@') ? label : "@#{label}"}"
    )
  end
end
