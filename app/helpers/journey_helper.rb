# Draws "Where customers stop": a band that is as thick as the number of customers at each step.
module JourneyHelper
  JOURNEY_HEIGHT = 176
  # Pink while they are only talking, teal while they give the order, blue once they have seen it.
  JOURNEY_COLORS = { messaged: "#b04a86", asked: "#b04a86", wanted: "#21857a", number: "#21857a", shown: "#4a69a3" }.freeze

  # In pixels. Never so thin that it disappears.
  def journey_thickness(count, total)
    return 4 if count.zero?

    [ (JOURNEY_HEIGHT * count / total.to_f).round, 14 ].max
  end

  # Each step is 100 wide: flat in the middle, and curving into the next one around the line between them.
  def journey_band(thicknesses)
    middle = JOURNEY_HEIGHT / 2.0
    side = lambda do |sign|
      thicknesses.each_with_index.flat_map do |thickness, index|
        [ [ index.zero? ? 0 : (index * 100) + 25, middle + (sign * thickness / 2.0) ],
          [ index == thicknesses.size - 1 ? (index + 1) * 100 : (index * 100) + 75, middle + (sign * thickness / 2.0) ] ]
      end
    end
    "M#{journey_curve(side.call(-1))} L#{journey_curve(side.call(1).reverse)} Z"
  end

  # The two longest parts: "2d 3h", "5h 10m", "12m".
  def short_duration(seconds)
    minutes = (seconds / 60).floor
    days, minutes = minutes.divmod(1440)
    hours, minutes = minutes.divmod(60)
    return "#{days}d #{hours}h" if days.positive?

    hours.positive? ? "#{hours}h #{minutes}m" : "#{minutes}m"
  end

  private

  def journey_curve(points)
    points.each_cons(2).reduce(points.first.join(",")) do |path, ((x1, y1), (x2, y2))|
      between = (x1 + x2) / 2.0
      "#{path} C#{between},#{y1} #{between},#{y2} #{x2},#{y2}"
    end
  end
end
