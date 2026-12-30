require "test_helper"

class JourneyHelperTest < ActionView::TestCase
  test "the band is as thick as the count, and never disappears" do
    assert_equal [ 176, 88, 14, 4 ], [ 100, 50, 1, 0 ].map { |count| journey_thickness(count, 100) }
  end

  test "the band runs over the whole width and back" do
    band = journey_band([ 176, 88 ])

    assert_match(/\AM0,0\.0 /, band)
    assert_includes band, "200,44.0"
    assert_includes band, "L200,132.0"
    assert band.end_with?("0,176.0 Z")
  end

  test "durations show their two longest parts" do
    assert_equal [ "2d 3h", "5h 10m", "12m", "0m" ], [ 51.hours, 310.minutes, 12.minutes, 5.seconds ].map { |time| short_duration(time) }
  end
end
