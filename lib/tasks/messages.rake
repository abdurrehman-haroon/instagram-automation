namespace :messages do
  desc "Set message_type on messages saved before it existed. Safe to run again; changes nothing else."
  task backfill_types: :environment do
    updated = 0
    InstagramMessage.where(message_type: "text").includes(:external_logs).find_each do |message|
      type = InstagramMessage.type_for(message.payload["message"])
      next if type == "text"

      message.update_columns(message_type: type)
      updated += 1
    end
    puts "Updated #{updated} messages."
  end
end
