class PostsController < ApplicationController
  before_action :set_post, only: :publish_now

  def index
    @instagram_account = InstagramAccount.singleton
    @posts = Post.order(created_at: :desc)
  end

  def new
    @post = Post.new(scheduled_at: 1.hour.from_now.change(sec: 0))
  end

  def create
    @post = Post.new(post_attributes)
    attach_cloudinary_image!(@post)

    if @post.errors.any?
      render :new, status: :unprocessable_entity and return
    end

    if @post.image_url.blank?
      @post.errors.add(:image_url, "must be provided or upload a file")
      render :new, status: :unprocessable_entity and return
    end

    if @post.save
      enqueue_publication(@post)
      redirect_to posts_path, notice: "Post scheduled"
    else
      render :new, status: :unprocessable_entity
    end
  end

  def publish_now
    Instagram::PublishPostJob.perform_later(@post.id)
    redirect_back_or_to posts_path, notice: "Publish job enqueued"
  end

  private

  def set_post
    @post = Post.find(params[:id])
  end

  def post_attributes
    attrs = params.require(:post).permit(:image_url, :caption)
    attrs[:scheduled_at] = parse_scheduled_at
    attrs
  end

  def parse_scheduled_at
    value = params.dig(:post, :scheduled_at)
    return if value.blank?

    Time.zone.parse(value)
  rescue ArgumentError
    nil
  end

  def enqueue_publication(post)
    if post.scheduled_at.future?
      Instagram::PublishPostJob.set(wait_until: post.scheduled_at).perform_later(post.id)
    else
      Instagram::PublishPostJob.perform_later(post.id)
    end
  end

  def attach_cloudinary_image!(post)
    upload = params.dig(:post, :image_file)
    return unless upload.present?

    unless cloudinary_configured?
      post.errors.add(:base, "Cloudinary is not configured; provide CLOUDINARY_* env vars or use image URL")
      return
    end

    response = Cloudinary::Uploader.upload(upload.tempfile.path)
    post.image_url = response["secure_url"]
  rescue StandardError => e
    post.errors.add(:base, "Upload failed: #{e.message}")
  end

  def cloudinary_configured?
    defined?(Cloudinary) && Cloudinary.config.cloud_name.present?
  end

  def redirect_back_or_to(path, **opts)
    redirect_back(fallback_location: path, **opts)
  end
end
