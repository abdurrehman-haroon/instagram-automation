require "test_helper"

class InstagramCommentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_account
  end

  test "index searches direct comment identity columns" do
    create_comment!(
      comment_id: "comment-search-1",
      platform_comment_id: "platform-search-1",
      media_id: "media-search-1",
      parent_comment_id: "parent-search-1",
      commenter_id: "commenter-search-1",
      commenter_username: "search_user",
      comment_text: "direct searchable comment"
    )

    get admin_instagram_comments_path(q: "direct searchable")
    assert_response :success
    assert_includes response.body, "comment-search-1"

    get admin_instagram_comments_path(q: "search_user")
    assert_response :success
    assert_includes response.body, "comment-search-1"

    get admin_instagram_comments_path(q: "media-search-1")
    assert_response :success
    assert_includes response.body, "comment-search-1"
  end

  test "index filters by direct commenter id" do
    create_comment!(comment_id: "comment-filter-1", commenter_id: "commenter-filter-1")
    create_comment!(comment_id: "comment-filter-2", commenter_id: "commenter-filter-2")

    get admin_instagram_comments_path(sender_id: "commenter-filter-1")

    assert_response :success
    assert_includes response.body, "comment-filter-1"
    assert_not_includes response.body, "comment-filter-2"
  end

  test "index does not expose unsupported system role filter" do
    create_comment!(comment_id: "comment-visible-1")

    get admin_instagram_comments_path

    assert_response :success
    assert_select "select[name=role] option[value=system]", count: 0
    assert_includes response.body, "comment-visible-1"
  end

  test "index ignores unsupported role filter values" do
    create_comment!(comment_id: "comment-visible-2")

    get admin_instagram_comments_path(role: "system")

    assert_response :success
    assert_includes response.body, "comment-visible-2"
  end

  test "index lists latest comment event first" do
    old_comment = create_comment!(
      comment_id: "old-comment-event",
      comment_text: "old comment event",
      created_at: 2.hours.ago
    )
    new_comment = create_comment!(
      comment_id: "new-comment-event",
      comment_text: "new comment event",
      created_at: 1.hour.ago
    )

    get admin_instagram_comments_path

    assert_response :success
    assert response.body.index(new_comment.comment_id) < response.body.index(old_comment.comment_id)
  end

  private

  def create_comment!(attributes)
    InstagramComment.create!(
      {
        comment_id: "comment-#{SecureRandom.hex(4)}",
        role: "customer",
        status: InstagramComment.status_by_slug!("comment_reply_skipped")
      }.merge(attributes)
    )
  end
end
