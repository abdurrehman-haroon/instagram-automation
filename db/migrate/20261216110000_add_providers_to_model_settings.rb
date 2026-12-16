class AddProvidersToModelSettings < ActiveRecord::Migration[8.1]
  # Model names now say which provider runs them, as "provider:model", so one list can mix providers.
  # The models saved so far all run on Groq, so they keep working. New rows try DeepInfra first, with Groq's
  # free tier as the fallback. Photos get a list too, so a photo model can fall back like the others.
  OLD_AI_MODELS = %w[openai/gpt-oss-120b openai/gpt-oss-20b qwen/qwen3.8-27b].freeze
  OLD_VOICE_MODELS = %w[whisper-large-v3-turbo whisper-large-v3].freeze
  OLD_VISION_MODEL = "qwen/qwen3.8-27b".freeze
  AI_MODELS = %w[deepinfra:openai/gpt-oss-120b deepinfra:openai/gpt-oss-20b groq:openai/gpt-oss-120b groq:openai/gpt-oss-20b].freeze
  VOICE_MODELS = %w[deepinfra:Qwen/Qwen3-ASR-1.7B deepinfra:openai/whisper-large-v3 groq:whisper-large-v3-turbo].freeze
  VISION_MODELS = %w[deepinfra:Qwen/Qwen3-VL-30B-A3B-Instruct groq:qwen/qwen3.8-27b].freeze

  def up
    add_column :dm_settings, :vision_models, :string, array: true, null: false, default: VISION_MODELS
    execute <<~SQL
      UPDATE dm_settings SET
        ai_models = ARRAY(SELECT 'groq:' || name FROM unnest(ai_models) WITH ORDINALITY AS t(name, position) ORDER BY position),
        voice_models = ARRAY(SELECT 'groq:' || name FROM unnest(voice_models) WITH ORDINALITY AS t(name, position) ORDER BY position),
        vision_models = ARRAY['groq:' || vision_model]
    SQL
    remove_column :dm_settings, :vision_model
    change_column_default :dm_settings, :ai_models, from: OLD_AI_MODELS, to: AI_MODELS
    change_column_default :dm_settings, :voice_models, from: OLD_VOICE_MODELS, to: VOICE_MODELS
  end

  def down
    add_column :dm_settings, :vision_model, :string, null: false, default: OLD_VISION_MODEL
    execute <<~SQL
      UPDATE dm_settings SET
        ai_models = ARRAY(SELECT split_part(name, ':', 2) FROM unnest(ai_models) WITH ORDINALITY AS t(name, position) ORDER BY position),
        voice_models = ARRAY(SELECT split_part(name, ':', 2) FROM unnest(voice_models) WITH ORDINALITY AS t(name, position) ORDER BY position),
        vision_model = split_part(vision_models[1], ':', 2)
    SQL
    remove_column :dm_settings, :vision_models
    change_column_default :dm_settings, :ai_models, from: AI_MODELS, to: OLD_AI_MODELS
    change_column_default :dm_settings, :voice_models, from: VOICE_MODELS, to: OLD_VOICE_MODELS
  end
end
