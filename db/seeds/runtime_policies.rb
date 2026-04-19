prompt_profile = PromptProfile.find_or_initialize_by(key: "default", version: 1)
prompt_profile.name = "Default Prompt Profile"
prompt_profile.description = "Baseline prompt instructions aligned with existing production behavior."
prompt_profile.profile = PromptProfile::DEFAULT_PROFILE
prompt_profile.is_active = true
prompt_profile.save!
PromptProfile.where(key: prompt_profile.key).where.not(id: prompt_profile.id).update_all(is_active: false)

messaging_policy = MessagingPolicy.find_or_initialize_by(key: "default", version: 1)
messaging_policy.name = "Default Messaging Policy"
messaging_policy.description = "Message coalescing and send-mode defaults matching current behavior."
messaging_policy.policy = MessagingPolicy::DEFAULT_POLICY
messaging_policy.is_active = true
messaging_policy.save!
MessagingPolicy.where(key: messaging_policy.key).where.not(id: messaging_policy.id).update_all(is_active: false)
