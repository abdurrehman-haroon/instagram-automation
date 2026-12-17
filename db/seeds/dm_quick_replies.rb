# Default buttons. Only missing ones are added, so changes made in the dashboard are kept.
[
  { moment: "product_shared", action: "wants_item", position: 1,
    titles: { "english" => "I want this", "roman_urdu" => "Mujhe yeh chahiye", "urdu" => "مجھے یہ چاہیے" } },
  { moment: "product_shared", action: "has_question", position: 2,
    titles: { "english" => "I have a question", "roman_urdu" => "Sawal poochna hai", "urdu" => "سوال پوچھنا ہے" } },
  *[
    [ "Karachi", "کراچی" ], [ "Lahore", "لاہور" ], [ "Islamabad", "اسلام آباد" ], [ "Rawalpindi", "راولپنڈی" ],
    [ "Faisalabad", "فیصل آباد" ], [ "Multan", "ملتان" ], [ "Peshawar", "پشاور" ], [ "Quetta", "کوئٹہ" ],
    [ "Sialkot", "سیالکوٹ" ], [ "Gujranwala", "گوجرانوالہ" ], [ "Hyderabad", "حیدرآباد" ], [ "Abbottabad", "ایبٹ آباد" ]
  ].each_with_index.map do |(city, urdu), index|
    { moment: "ask_city", action: "set_city", value: city, position: index + 1,
      titles: { "english" => city, "roman_urdu" => city, "urdu" => urdu } }
  end,
  { moment: "ask_city", action: "type_city", position: 99,
    titles: { "english" => "Other city", "roman_urdu" => "Koi aur shehar", "urdu" => "کوئی اور شہر" } },
  { moment: "confirm_details", action: "use_saved", position: 1,
    titles: { "english" => "Yes, same", "roman_urdu" => "Haan, wohi", "urdu" => "جی، وہی" } },
  { moment: "confirm_details", action: "change_details", position: 2,
    titles: { "english" => "Change them", "roman_urdu" => "Badalni hain", "urdu" => "بدلنی ہیں" } }
].each do |button|
  next if DmQuickReply.where(moment: button[:moment], action: button[:action], value: button[:value]).exists?

  DmQuickReply.create!(button)
end
