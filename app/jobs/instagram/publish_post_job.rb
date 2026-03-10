module Instagram
  class PublishPostJob < ApplicationJob
    queue_as :default

    def perform(post_id)
      post = Post.find_by(id: post_id)
      return unless post
      return if post.published_at.present?

      account = InstagramAccount.singleton
      raise "Instagram account not connected" unless account.connected?

      Instagram::Publisher.new(account: account).publish_image!(
        image_url: post.image_url,
        caption: post.caption
      )

      post.update!(published_at: Time.current, publish_error: nil)
    rescue StandardError => e
      post.update(publish_error: e.message) if post&.persisted?
      raise
    end
  end
end
