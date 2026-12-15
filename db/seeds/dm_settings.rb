# Creates the settings row with the defaults from the table. Values changed later are left alone.
settings = DmSetting.current
# Furniture questions are sent to the business's home and furniture page.
settings.update!(other_page_username: "faradinihome") if settings.other_page_username.blank?
