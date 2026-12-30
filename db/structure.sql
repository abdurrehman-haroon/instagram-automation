SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: active_storage_attachments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_attachments (
    id bigint NOT NULL,
    name character varying NOT NULL,
    record_type character varying NOT NULL,
    record_id bigint NOT NULL,
    blob_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: active_storage_attachments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.active_storage_attachments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: active_storage_attachments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.active_storage_attachments_id_seq OWNED BY public.active_storage_attachments.id;


--
-- Name: active_storage_blobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_blobs (
    id bigint NOT NULL,
    key character varying NOT NULL,
    filename character varying NOT NULL,
    content_type character varying,
    metadata text,
    service_name character varying NOT NULL,
    byte_size bigint NOT NULL,
    checksum character varying,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: active_storage_blobs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.active_storage_blobs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: active_storage_blobs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.active_storage_blobs_id_seq OWNED BY public.active_storage_blobs.id;


--
-- Name: active_storage_variant_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_variant_records (
    id bigint NOT NULL,
    blob_id bigint NOT NULL,
    variation_digest character varying NOT NULL
);


--
-- Name: active_storage_variant_records_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.active_storage_variant_records_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: active_storage_variant_records_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.active_storage_variant_records_id_seq OWNED BY public.active_storage_variant_records.id;


--
-- Name: ar_internal_metadata; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ar_internal_metadata (
    key character varying NOT NULL,
    value character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: customer_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.customer_items (
    id bigint NOT NULL,
    instagram_contact_id bigint NOT NULL,
    instagram_conversation_id bigint NOT NULL,
    lead_id bigint,
    first_message_id bigint,
    number integer NOT NULL,
    source character varying NOT NULL,
    order_type character varying DEFAULT 'unknown'::character varying NOT NULL,
    name character varying,
    url character varying,
    media_id character varying,
    description text,
    variant character varying,
    price numeric(10,2),
    currency character varying,
    vat numeric(10,2),
    status character varying DEFAULT 'asked'::character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    quantity integer DEFAULT 1 NOT NULL,
    CONSTRAINT customer_items_order_type CHECK (((order_type)::text = ANY ((ARRAY['custom'::character varying, 'in_stock'::character varying, 'unknown'::character varying])::text[]))),
    CONSTRAINT customer_items_quantity CHECK ((quantity > 0)),
    CONSTRAINT customer_items_source CHECK (((source)::text = ANY ((ARRAY['link'::character varying, 'our_post'::character varying, 'screenshot'::character varying, 'description'::character varying])::text[]))),
    CONSTRAINT customer_items_status CHECK (((status)::text = ANY ((ARRAY['asked'::character varying, 'wants'::character varying, 'declined'::character varying, 'ordered'::character varying])::text[])))
);


--
-- Name: customer_items_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.customer_items_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: customer_items_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.customer_items_id_seq OWNED BY public.customer_items.id;


--
-- Name: data_deletion_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.data_deletion_requests (
    id bigint NOT NULL,
    confirmation_code character varying NOT NULL,
    meta_user_id character varying NOT NULL,
    account_disconnected boolean DEFAULT false NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: data_deletion_requests_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.data_deletion_requests_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: data_deletion_requests_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.data_deletion_requests_id_seq OWNED BY public.data_deletion_requests.id;


--
-- Name: dispositions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dispositions (
    id bigint NOT NULL,
    status_id bigint NOT NULL,
    name character varying NOT NULL,
    slug character varying NOT NULL,
    "position" integer DEFAULT 0 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: dispositions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.dispositions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: dispositions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.dispositions_id_seq OWNED BY public.dispositions.id;


--
-- Name: dm_quick_replies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dm_quick_replies (
    id bigint NOT NULL,
    moment character varying NOT NULL,
    action character varying NOT NULL,
    titles jsonb DEFAULT '{}'::jsonb NOT NULL,
    reply_texts jsonb DEFAULT '{}'::jsonb NOT NULL,
    value character varying,
    "position" integer DEFAULT 0 NOT NULL,
    active boolean DEFAULT true NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: dm_quick_replies_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.dm_quick_replies_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: dm_quick_replies_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.dm_quick_replies_id_seq OWNED BY public.dm_quick_replies.id;


--
-- Name: dm_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dm_settings (
    id bigint NOT NULL,
    ai_replies_per_hour integer DEFAULT 20 NOT NULL,
    ai_models character varying[] DEFAULT '{deepinfra:openai/gpt-oss-120b,deepinfra:openai/gpt-oss-20b,groq:openai/gpt-oss-120b,groq:openai/gpt-oss-20b}'::character varying[] NOT NULL,
    voice_notes_enabled boolean DEFAULT true NOT NULL,
    voice_models character varying[] DEFAULT '{deepinfra:Qwen/Qwen3-ASR-1.7B,deepinfra:openai/whisper-large-v3,groq:whisper-large-v3-turbo}'::character varying[] NOT NULL,
    voice_note_max_megabytes integer DEFAULT 3 NOT NULL,
    quick_replies_enabled boolean DEFAULT true NOT NULL,
    follow_up_enabled boolean DEFAULT true NOT NULL,
    follow_up_after_ask_minutes integer DEFAULT 120 NOT NULL,
    follow_up_after_product_minutes integer DEFAULT 240 NOT NULL,
    quiet_hours_start integer DEFAULT 22 NOT NULL,
    quiet_hours_end integer DEFAULT 10 NOT NULL,
    time_zone character varying DEFAULT 'Asia/Karachi'::character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    send_replies boolean DEFAULT true NOT NULL,
    comment_private_replies boolean DEFAULT true NOT NULL,
    max_context_messages integer DEFAULT 6 NOT NULL,
    assistant_rules text[] DEFAULT '{}'::text[] NOT NULL,
    other_page_username character varying,
    other_page_topics character varying[] DEFAULT '{furniture,sofa,"bubble sofa","sofa set","dining table","coffee table","side table","console table",trolley,trolly,"serving trolley",bed,wardrobe,cabinet,bookshelf,"home decor",almari,almirah,kursi,kursiyan,mez,dining,"dining set",table,chair,stool,ottoman,mattress,dresser,"shoe rack",drawer}'::character varying[] NOT NULL,
    vision_models character varying[] DEFAULT '{deepinfra:Qwen/Qwen3-VL-30B-A3B-Instruct,groq:qwen/qwen3.8-27b}'::character varying[] NOT NULL,
    CONSTRAINT dm_settings_single_row CHECK ((id = 1))
);


--
-- Name: dm_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.dm_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: dm_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.dm_settings_id_seq OWNED BY public.dm_settings.id;


--
-- Name: external_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.external_logs (
    id bigint NOT NULL,
    loggable_type character varying NOT NULL,
    loggable_id bigint NOT NULL,
    payload jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    kind character varying DEFAULT 'payload'::character varying NOT NULL
);


--
-- Name: external_logs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.external_logs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: external_logs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.external_logs_id_seq OWNED BY public.external_logs.id;


--
-- Name: incoming_webhooks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.incoming_webhooks (
    id bigint NOT NULL,
    source character varying NOT NULL,
    object_type character varying,
    event_type character varying,
    entry_id character varying,
    sender_id character varying,
    recipient_id character varying,
    message_id character varying,
    received_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: incoming_webhooks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.incoming_webhooks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: incoming_webhooks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.incoming_webhooks_id_seq OWNED BY public.incoming_webhooks.id;


--
-- Name: instagram_account_business_contents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.instagram_account_business_contents (
    id bigint NOT NULL,
    instagram_account_id bigint NOT NULL,
    profile jsonb DEFAULT '{}'::jsonb NOT NULL,
    faq_entries jsonb DEFAULT '[]'::jsonb NOT NULL,
    policy_entries jsonb DEFAULT '[]'::jsonb NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: instagram_account_business_contents_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.instagram_account_business_contents_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: instagram_account_business_contents_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.instagram_account_business_contents_id_seq OWNED BY public.instagram_account_business_contents.id;


--
-- Name: instagram_accounts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.instagram_accounts (
    id bigint NOT NULL,
    ig_user_id character varying,
    access_token text,
    token_expires_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    email character varying,
    password_digest character varying,
    meta_user_id character varying,
    connection_error character varying,
    connection_alerted_at timestamp(6) without time zone
);


--
-- Name: instagram_accounts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.instagram_accounts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: instagram_accounts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.instagram_accounts_id_seq OWNED BY public.instagram_accounts.id;


--
-- Name: instagram_comments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.instagram_comments (
    id bigint NOT NULL,
    comment_id character varying NOT NULL,
    incoming_webhook_id bigint,
    status_id bigint NOT NULL,
    disposition_id bigint,
    reply_text text,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    role character varying DEFAULT 'customer'::character varying NOT NULL,
    skip_reason character varying,
    error_message text,
    handoff_email_sent_at timestamp(6) without time zone,
    platform_comment_id character varying,
    media_id character varying,
    parent_comment_id character varying,
    commenter_id character varying,
    commenter_username character varying,
    comment_text text,
    instagram_contact_id bigint,
    private_reply_sent_at timestamp(6) without time zone
);


--
-- Name: instagram_comments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.instagram_comments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: instagram_comments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.instagram_comments_id_seq OWNED BY public.instagram_comments.id;


--
-- Name: instagram_contacts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.instagram_contacts (
    id bigint NOT NULL,
    ig_scoped_user_id character varying NOT NULL,
    username character varying,
    name character varying,
    last_seen_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    phone_number character varying,
    city character varying,
    address text,
    language character varying,
    details_updated_at timestamp(6) without time zone,
    kind character varying,
    maybe_personal_at timestamp(6) without time zone,
    details_by jsonb DEFAULT '{}'::jsonb NOT NULL,
    CONSTRAINT instagram_contacts_kind CHECK (((kind)::text = ANY ((ARRAY['customer'::character varying, 'personal'::character varying, 'test'::character varying])::text[])))
);


--
-- Name: instagram_contacts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.instagram_contacts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: instagram_contacts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.instagram_contacts_id_seq OWNED BY public.instagram_contacts.id;


--
-- Name: instagram_conversations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.instagram_conversations (
    id bigint NOT NULL,
    instagram_contact_id bigint NOT NULL,
    platform_conversation_id character varying,
    started_at timestamp(6) without time zone,
    last_message_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    status_id bigint NOT NULL,
    disposition_id bigint,
    handoff_active boolean DEFAULT false NOT NULL,
    handoff_at timestamp(6) without time zone,
    last_human_message_at timestamp(6) without time zone,
    last_ai_processed_message_id bigint,
    team_alerted_at timestamp(6) without time zone,
    follow_up_sent_at timestamp(6) without time zone,
    ai_turn_claimed_until timestamp(6) without time zone,
    summary text,
    summary_through_message_id bigint,
    summary_updated_at timestamp(6) without time zone,
    stage character varying DEFAULT 'new_or_unclear'::character varying NOT NULL,
    refused character varying[] DEFAULT '{}'::character varying[] NOT NULL,
    ask_counts jsonb DEFAULT '{}'::jsonb NOT NULL,
    last_asked character varying,
    inappropriate_quiet boolean DEFAULT false NOT NULL,
    asked_about_order_at timestamp(6) without time zone,
    CONSTRAINT instagram_conversations_last_asked CHECK (((last_asked)::text = ANY ((ARRAY['product'::character varying, 'more_items'::character varying, 'phone'::character varying, 'city'::character varying, 'address'::character varying, 'confirm'::character varying])::text[]))),
    CONSTRAINT instagram_conversations_stage CHECK (((stage)::text = ANY ((ARRAY['new_or_unclear'::character varying, 'needs_product_reference'::character varying, 'needs_buyer_intent'::character varying, 'needs_phone'::character varying, 'needs_city'::character varying, 'needs_address'::character varying, 'has_product_reference'::character varying, 'ready_for_human'::character varying, 'soft_closed'::character varying])::text[])))
);


--
-- Name: instagram_conversations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.instagram_conversations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: instagram_conversations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.instagram_conversations_id_seq OWNED BY public.instagram_conversations.id;


--
-- Name: instagram_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.instagram_messages (
    id bigint NOT NULL,
    instagram_contact_id bigint NOT NULL,
    instagram_conversation_id bigint NOT NULL,
    incoming_webhook_id bigint,
    platform_message_id character varying,
    direction character varying NOT NULL,
    sent_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    role character varying NOT NULL,
    content text,
    received_at timestamp(6) without time zone,
    status_id bigint NOT NULL,
    disposition_id bigint,
    in_reply_to_platform_message_id character varying,
    error_message text,
    reaction character varying,
    voice_transcript text,
    message_type character varying DEFAULT 'text'::character varying NOT NULL,
    CONSTRAINT chk_instagram_messages_direction_enum CHECK (((direction)::text = ANY (ARRAY[('inbound'::character varying)::text, ('outbound'::character varying)::text]))),
    CONSTRAINT chk_instagram_messages_message_type CHECK (((message_type)::text = ANY ((ARRAY['button_tap'::character varying, 'voice_note'::character varying, 'image'::character varying, 'video'::character varying, 'story_reply'::character varying, 'story_mention'::character varying, 'shared_post'::character varying, 'ad_reply'::character varying, 'file'::character varying, 'text'::character varying, 'follow_up'::character varying, 'other'::character varying])::text[]))),
    CONSTRAINT chk_instagram_messages_role_enum CHECK (((role)::text = ANY (ARRAY[('customer'::character varying)::text, ('assistant'::character varying)::text, ('human'::character varying)::text, ('system'::character varying)::text])))
);


--
-- Name: instagram_messages_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.instagram_messages_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: instagram_messages_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.instagram_messages_id_seq OWNED BY public.instagram_messages.id;


--
-- Name: leads; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.leads (
    id bigint NOT NULL,
    instagram_conversation_id bigint NOT NULL,
    instagram_contact_id bigint NOT NULL,
    stage character varying DEFAULT 'browsing'::character varying NOT NULL,
    ready_at timestamp(6) without time zone,
    emailed_at timestamp(6) without time zone,
    closed_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    confirmed_details character varying[] DEFAULT '{}'::character varying[] NOT NULL,
    order_confirmed_at timestamp(6) without time zone,
    order_shown_at timestamp(6) without time zone,
    wanted_at timestamp(6) without time zone,
    CONSTRAINT leads_stage CHECK (((stage)::text = ANY ((ARRAY['browsing'::character varying, 'interested'::character varying, 'contactable'::character varying, 'ready'::character varying])::text[])))
);


--
-- Name: leads_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.leads_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: leads_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.leads_id_seq OWNED BY public.leads.id;


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);


--
-- Name: status_transitions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.status_transitions (
    id bigint NOT NULL,
    statusable_type character varying NOT NULL,
    statusable_id bigint NOT NULL,
    from_status_id bigint,
    to_status_id bigint NOT NULL,
    from_disposition_id bigint,
    to_disposition_id bigint,
    notes text,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: status_transitions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.status_transitions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: status_transitions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.status_transitions_id_seq OWNED BY public.status_transitions.id;


--
-- Name: statuses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.statuses (
    id bigint NOT NULL,
    name character varying NOT NULL,
    slug character varying NOT NULL,
    "position" integer DEFAULT 0 NOT NULL,
    requires_disposition boolean DEFAULT false NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    statusable_type character varying NOT NULL
);


--
-- Name: statuses_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.statuses_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: statuses_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.statuses_id_seq OWNED BY public.statuses.id;


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id bigint NOT NULL,
    email character varying NOT NULL,
    password_digest character varying NOT NULL,
    role character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT users_role CHECK (((role)::text = ANY ((ARRAY['admin'::character varying, 'owner'::character varying])::text[])))
);


--
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.users_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: users_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.users_id_seq OWNED BY public.users.id;


--
-- Name: active_storage_attachments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments ALTER COLUMN id SET DEFAULT nextval('public.active_storage_attachments_id_seq'::regclass);


--
-- Name: active_storage_blobs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_blobs ALTER COLUMN id SET DEFAULT nextval('public.active_storage_blobs_id_seq'::regclass);


--
-- Name: active_storage_variant_records id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_variant_records ALTER COLUMN id SET DEFAULT nextval('public.active_storage_variant_records_id_seq'::regclass);


--
-- Name: customer_items id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.customer_items ALTER COLUMN id SET DEFAULT nextval('public.customer_items_id_seq'::regclass);


--
-- Name: data_deletion_requests id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_deletion_requests ALTER COLUMN id SET DEFAULT nextval('public.data_deletion_requests_id_seq'::regclass);


--
-- Name: dispositions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dispositions ALTER COLUMN id SET DEFAULT nextval('public.dispositions_id_seq'::regclass);


--
-- Name: dm_quick_replies id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dm_quick_replies ALTER COLUMN id SET DEFAULT nextval('public.dm_quick_replies_id_seq'::regclass);


--
-- Name: dm_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dm_settings ALTER COLUMN id SET DEFAULT nextval('public.dm_settings_id_seq'::regclass);


--
-- Name: external_logs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.external_logs ALTER COLUMN id SET DEFAULT nextval('public.external_logs_id_seq'::regclass);


--
-- Name: incoming_webhooks id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.incoming_webhooks ALTER COLUMN id SET DEFAULT nextval('public.incoming_webhooks_id_seq'::regclass);


--
-- Name: instagram_account_business_contents id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_account_business_contents ALTER COLUMN id SET DEFAULT nextval('public.instagram_account_business_contents_id_seq'::regclass);


--
-- Name: instagram_accounts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_accounts ALTER COLUMN id SET DEFAULT nextval('public.instagram_accounts_id_seq'::regclass);


--
-- Name: instagram_comments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_comments ALTER COLUMN id SET DEFAULT nextval('public.instagram_comments_id_seq'::regclass);


--
-- Name: instagram_contacts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_contacts ALTER COLUMN id SET DEFAULT nextval('public.instagram_contacts_id_seq'::regclass);


--
-- Name: instagram_conversations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_conversations ALTER COLUMN id SET DEFAULT nextval('public.instagram_conversations_id_seq'::regclass);


--
-- Name: instagram_messages id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_messages ALTER COLUMN id SET DEFAULT nextval('public.instagram_messages_id_seq'::regclass);


--
-- Name: leads id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.leads ALTER COLUMN id SET DEFAULT nextval('public.leads_id_seq'::regclass);


--
-- Name: status_transitions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.status_transitions ALTER COLUMN id SET DEFAULT nextval('public.status_transitions_id_seq'::regclass);


--
-- Name: statuses id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.statuses ALTER COLUMN id SET DEFAULT nextval('public.statuses_id_seq'::regclass);


--
-- Name: users id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users ALTER COLUMN id SET DEFAULT nextval('public.users_id_seq'::regclass);


--
-- Name: active_storage_attachments active_storage_attachments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments
    ADD CONSTRAINT active_storage_attachments_pkey PRIMARY KEY (id);


--
-- Name: active_storage_blobs active_storage_blobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_blobs
    ADD CONSTRAINT active_storage_blobs_pkey PRIMARY KEY (id);


--
-- Name: active_storage_variant_records active_storage_variant_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_variant_records
    ADD CONSTRAINT active_storage_variant_records_pkey PRIMARY KEY (id);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: customer_items customer_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.customer_items
    ADD CONSTRAINT customer_items_pkey PRIMARY KEY (id);


--
-- Name: data_deletion_requests data_deletion_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_deletion_requests
    ADD CONSTRAINT data_deletion_requests_pkey PRIMARY KEY (id);


--
-- Name: dispositions dispositions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dispositions
    ADD CONSTRAINT dispositions_pkey PRIMARY KEY (id);


--
-- Name: dm_quick_replies dm_quick_replies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dm_quick_replies
    ADD CONSTRAINT dm_quick_replies_pkey PRIMARY KEY (id);


--
-- Name: dm_settings dm_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dm_settings
    ADD CONSTRAINT dm_settings_pkey PRIMARY KEY (id);


--
-- Name: external_logs external_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.external_logs
    ADD CONSTRAINT external_logs_pkey PRIMARY KEY (id);


--
-- Name: incoming_webhooks incoming_webhooks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.incoming_webhooks
    ADD CONSTRAINT incoming_webhooks_pkey PRIMARY KEY (id);


--
-- Name: instagram_account_business_contents instagram_account_business_contents_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_account_business_contents
    ADD CONSTRAINT instagram_account_business_contents_pkey PRIMARY KEY (id);


--
-- Name: instagram_accounts instagram_accounts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_accounts
    ADD CONSTRAINT instagram_accounts_pkey PRIMARY KEY (id);


--
-- Name: instagram_comments instagram_comments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_comments
    ADD CONSTRAINT instagram_comments_pkey PRIMARY KEY (id);


--
-- Name: instagram_contacts instagram_contacts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_contacts
    ADD CONSTRAINT instagram_contacts_pkey PRIMARY KEY (id);


--
-- Name: instagram_conversations instagram_conversations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_conversations
    ADD CONSTRAINT instagram_conversations_pkey PRIMARY KEY (id);


--
-- Name: instagram_messages instagram_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_messages
    ADD CONSTRAINT instagram_messages_pkey PRIMARY KEY (id);


--
-- Name: leads leads_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.leads
    ADD CONSTRAINT leads_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: status_transitions status_transitions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.status_transitions
    ADD CONSTRAINT status_transitions_pkey PRIMARY KEY (id);


--
-- Name: statuses statuses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.statuses
    ADD CONSTRAINT statuses_pkey PRIMARY KEY (id);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: idx_instagram_messages_platform_id_unique; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_instagram_messages_platform_id_unique ON public.instagram_messages USING btree (platform_message_id) WHERE (platform_message_id IS NOT NULL);


--
-- Name: idx_instagram_messages_reply_link; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_instagram_messages_reply_link ON public.instagram_messages USING btree (instagram_conversation_id, role, in_reply_to_platform_message_id);


--
-- Name: idx_on_instagram_account_id_3cc835a303; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_on_instagram_account_id_3cc835a303 ON public.instagram_account_business_contents USING btree (instagram_account_id);


--
-- Name: idx_on_instagram_conversation_id_message_type_17f187952b; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_instagram_conversation_id_message_type_17f187952b ON public.instagram_messages USING btree (instagram_conversation_id, message_type);


--
-- Name: idx_status_transitions_statusable_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_status_transitions_statusable_created_at ON public.status_transitions USING btree (statusable_type, statusable_id, created_at);


--
-- Name: index_active_storage_attachments_on_blob_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_active_storage_attachments_on_blob_id ON public.active_storage_attachments USING btree (blob_id);


--
-- Name: index_active_storage_attachments_uniqueness; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_active_storage_attachments_uniqueness ON public.active_storage_attachments USING btree (record_type, record_id, name, blob_id);


--
-- Name: index_active_storage_blobs_on_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_active_storage_blobs_on_key ON public.active_storage_blobs USING btree (key);


--
-- Name: index_active_storage_variant_records_uniqueness; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_active_storage_variant_records_uniqueness ON public.active_storage_variant_records USING btree (blob_id, variation_digest);


--
-- Name: index_customer_items_on_first_message_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_customer_items_on_first_message_id ON public.customer_items USING btree (first_message_id);


--
-- Name: index_customer_items_on_instagram_contact_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_customer_items_on_instagram_contact_id ON public.customer_items USING btree (instagram_contact_id);


--
-- Name: index_customer_items_on_instagram_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_customer_items_on_instagram_conversation_id ON public.customer_items USING btree (instagram_conversation_id);


--
-- Name: index_customer_items_on_lead_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_customer_items_on_lead_id ON public.customer_items USING btree (lead_id);


--
-- Name: index_customer_items_on_lead_id_and_number; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_customer_items_on_lead_id_and_number ON public.customer_items USING btree (lead_id, number);


--
-- Name: index_customer_items_on_lead_id_and_url; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_customer_items_on_lead_id_and_url ON public.customer_items USING btree (lead_id, url) WHERE (url IS NOT NULL);


--
-- Name: index_customer_items_on_lead_id_media_id_and_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_customer_items_on_lead_id_media_id_and_name ON public.customer_items USING btree (lead_id, media_id, name) NULLS NOT DISTINCT WHERE (media_id IS NOT NULL);


--
-- Name: index_data_deletion_requests_on_confirmation_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_data_deletion_requests_on_confirmation_code ON public.data_deletion_requests USING btree (confirmation_code);


--
-- Name: index_dispositions_on_status_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_dispositions_on_status_id ON public.dispositions USING btree (status_id);


--
-- Name: index_dispositions_on_status_id_and_position; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_dispositions_on_status_id_and_position ON public.dispositions USING btree (status_id, "position");


--
-- Name: index_dispositions_on_status_id_and_slug; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_dispositions_on_status_id_and_slug ON public.dispositions USING btree (status_id, slug);


--
-- Name: index_dm_quick_replies_on_moment_and_position; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_dm_quick_replies_on_moment_and_position ON public.dm_quick_replies USING btree (moment, "position");


--
-- Name: index_external_logs_on_loggable_and_kind; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_external_logs_on_loggable_and_kind ON public.external_logs USING btree (loggable_type, loggable_id, kind);


--
-- Name: index_incoming_webhooks_on_message_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_incoming_webhooks_on_message_id ON public.incoming_webhooks USING btree (message_id);


--
-- Name: index_incoming_webhooks_on_object_type_and_entry_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_incoming_webhooks_on_object_type_and_entry_id ON public.incoming_webhooks USING btree (object_type, entry_id);


--
-- Name: index_incoming_webhooks_on_received_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_incoming_webhooks_on_received_at ON public.incoming_webhooks USING btree (received_at);


--
-- Name: index_incoming_webhooks_on_source_and_event_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_incoming_webhooks_on_source_and_event_type ON public.incoming_webhooks USING btree (source, event_type);


--
-- Name: index_instagram_comments_on_comment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_instagram_comments_on_comment_id ON public.instagram_comments USING btree (comment_id);


--
-- Name: index_instagram_comments_on_commenter_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_comments_on_commenter_id ON public.instagram_comments USING btree (commenter_id);


--
-- Name: index_instagram_comments_on_disposition_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_comments_on_disposition_id ON public.instagram_comments USING btree (disposition_id);


--
-- Name: index_instagram_comments_on_incoming_webhook_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_comments_on_incoming_webhook_id ON public.instagram_comments USING btree (incoming_webhook_id);


--
-- Name: index_instagram_comments_on_instagram_contact_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_comments_on_instagram_contact_id ON public.instagram_comments USING btree (instagram_contact_id);


--
-- Name: index_instagram_comments_on_parent_comment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_comments_on_parent_comment_id ON public.instagram_comments USING btree (parent_comment_id);


--
-- Name: index_instagram_comments_on_role; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_comments_on_role ON public.instagram_comments USING btree (role);


--
-- Name: index_instagram_comments_on_status_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_comments_on_status_id ON public.instagram_comments USING btree (status_id);


--
-- Name: index_instagram_contacts_on_ig_scoped_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_instagram_contacts_on_ig_scoped_user_id ON public.instagram_contacts USING btree (ig_scoped_user_id);


--
-- Name: index_instagram_contacts_on_last_seen_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_contacts_on_last_seen_at ON public.instagram_contacts USING btree (last_seen_at);


--
-- Name: index_instagram_conversations_on_disposition_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_conversations_on_disposition_id ON public.instagram_conversations USING btree (disposition_id);


--
-- Name: index_instagram_conversations_on_handoff_active; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_conversations_on_handoff_active ON public.instagram_conversations USING btree (handoff_active);


--
-- Name: index_instagram_conversations_on_instagram_contact_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_instagram_conversations_on_instagram_contact_id ON public.instagram_conversations USING btree (instagram_contact_id);


--
-- Name: index_instagram_conversations_on_last_ai_processed_message_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_conversations_on_last_ai_processed_message_id ON public.instagram_conversations USING btree (last_ai_processed_message_id);


--
-- Name: index_instagram_conversations_on_last_message_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_conversations_on_last_message_at ON public.instagram_conversations USING btree (last_message_at);


--
-- Name: index_instagram_conversations_on_platform_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_conversations_on_platform_conversation_id ON public.instagram_conversations USING btree (platform_conversation_id);


--
-- Name: index_instagram_conversations_on_status_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_conversations_on_status_id ON public.instagram_conversations USING btree (status_id);


--
-- Name: index_instagram_messages_on_conversation_and_sent_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_messages_on_conversation_and_sent_at ON public.instagram_messages USING btree (instagram_conversation_id, sent_at);


--
-- Name: index_instagram_messages_on_disposition_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_messages_on_disposition_id ON public.instagram_messages USING btree (disposition_id);


--
-- Name: index_instagram_messages_on_incoming_webhook_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_messages_on_incoming_webhook_id ON public.instagram_messages USING btree (incoming_webhook_id);


--
-- Name: index_instagram_messages_on_instagram_contact_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_messages_on_instagram_contact_id ON public.instagram_messages USING btree (instagram_contact_id);


--
-- Name: index_instagram_messages_on_instagram_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_messages_on_instagram_conversation_id ON public.instagram_messages USING btree (instagram_conversation_id);


--
-- Name: index_instagram_messages_on_role; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_messages_on_role ON public.instagram_messages USING btree (role);


--
-- Name: index_instagram_messages_on_sent_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_messages_on_sent_at ON public.instagram_messages USING btree (sent_at);


--
-- Name: index_instagram_messages_on_status_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_instagram_messages_on_status_id ON public.instagram_messages USING btree (status_id);


--
-- Name: index_leads_on_instagram_contact_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_leads_on_instagram_contact_id ON public.leads USING btree (instagram_contact_id);


--
-- Name: index_leads_on_instagram_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_leads_on_instagram_conversation_id ON public.leads USING btree (instagram_conversation_id);


--
-- Name: index_leads_one_open_per_conversation; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_leads_one_open_per_conversation ON public.leads USING btree (instagram_conversation_id) WHERE (closed_at IS NULL);


--
-- Name: index_status_transitions_on_from_disposition_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_status_transitions_on_from_disposition_id ON public.status_transitions USING btree (from_disposition_id);


--
-- Name: index_status_transitions_on_from_status_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_status_transitions_on_from_status_id ON public.status_transitions USING btree (from_status_id);


--
-- Name: index_status_transitions_on_to_disposition_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_status_transitions_on_to_disposition_id ON public.status_transitions USING btree (to_disposition_id);


--
-- Name: index_status_transitions_on_to_status_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_status_transitions_on_to_status_id ON public.status_transitions USING btree (to_status_id);


--
-- Name: index_statuses_on_statusable_type_and_position; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_statuses_on_statusable_type_and_position ON public.statuses USING btree (statusable_type, "position");


--
-- Name: index_statuses_on_statusable_type_and_slug; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_statuses_on_statusable_type_and_slug ON public.statuses USING btree (statusable_type, slug);


--
-- Name: index_users_on_lower_email; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_users_on_lower_email ON public.users USING btree (lower((email)::text));


--
-- Name: instagram_messages fk_rails_0a700e78ba; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_messages
    ADD CONSTRAINT fk_rails_0a700e78ba FOREIGN KEY (status_id) REFERENCES public.statuses(id);


--
-- Name: instagram_comments fk_rails_0b6144d386; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_comments
    ADD CONSTRAINT fk_rails_0b6144d386 FOREIGN KEY (incoming_webhook_id) REFERENCES public.incoming_webhooks(id);


--
-- Name: instagram_messages fk_rails_2d7a771489; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_messages
    ADD CONSTRAINT fk_rails_2d7a771489 FOREIGN KEY (instagram_contact_id) REFERENCES public.instagram_contacts(id);


--
-- Name: instagram_comments fk_rails_33a5a314f1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_comments
    ADD CONSTRAINT fk_rails_33a5a314f1 FOREIGN KEY (disposition_id) REFERENCES public.dispositions(id);


--
-- Name: status_transitions fk_rails_37aeb90463; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.status_transitions
    ADD CONSTRAINT fk_rails_37aeb90463 FOREIGN KEY (to_status_id) REFERENCES public.statuses(id);


--
-- Name: status_transitions fk_rails_3a2a4c0793; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.status_transitions
    ADD CONSTRAINT fk_rails_3a2a4c0793 FOREIGN KEY (from_disposition_id) REFERENCES public.dispositions(id);


--
-- Name: status_transitions fk_rails_3a61f99fc4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.status_transitions
    ADD CONSTRAINT fk_rails_3a61f99fc4 FOREIGN KEY (from_status_id) REFERENCES public.statuses(id);


--
-- Name: customer_items fk_rails_5c690d3a36; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.customer_items
    ADD CONSTRAINT fk_rails_5c690d3a36 FOREIGN KEY (first_message_id) REFERENCES public.instagram_messages(id) ON DELETE SET NULL;


--
-- Name: leads fk_rails_62ac1d8ed8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.leads
    ADD CONSTRAINT fk_rails_62ac1d8ed8 FOREIGN KEY (instagram_contact_id) REFERENCES public.instagram_contacts(id) ON DELETE CASCADE;


--
-- Name: customer_items fk_rails_665dd6d608; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.customer_items
    ADD CONSTRAINT fk_rails_665dd6d608 FOREIGN KEY (instagram_contact_id) REFERENCES public.instagram_contacts(id) ON DELETE CASCADE;


--
-- Name: instagram_conversations fk_rails_6f1c30424f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_conversations
    ADD CONSTRAINT fk_rails_6f1c30424f FOREIGN KEY (instagram_contact_id) REFERENCES public.instagram_contacts(id);


--
-- Name: status_transitions fk_rails_82e2b835a6; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.status_transitions
    ADD CONSTRAINT fk_rails_82e2b835a6 FOREIGN KEY (to_disposition_id) REFERENCES public.dispositions(id);


--
-- Name: instagram_messages fk_rails_93e9b5a111; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_messages
    ADD CONSTRAINT fk_rails_93e9b5a111 FOREIGN KEY (disposition_id) REFERENCES public.dispositions(id);


--
-- Name: instagram_account_business_contents fk_rails_97c8be604a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_account_business_contents
    ADD CONSTRAINT fk_rails_97c8be604a FOREIGN KEY (instagram_account_id) REFERENCES public.instagram_accounts(id);


--
-- Name: active_storage_variant_records fk_rails_993965df05; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_variant_records
    ADD CONSTRAINT fk_rails_993965df05 FOREIGN KEY (blob_id) REFERENCES public.active_storage_blobs(id);


--
-- Name: instagram_conversations fk_rails_9e80ac6170; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_conversations
    ADD CONSTRAINT fk_rails_9e80ac6170 FOREIGN KEY (disposition_id) REFERENCES public.dispositions(id);


--
-- Name: instagram_messages fk_rails_b3d575b6f1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_messages
    ADD CONSTRAINT fk_rails_b3d575b6f1 FOREIGN KEY (incoming_webhook_id) REFERENCES public.incoming_webhooks(id);


--
-- Name: active_storage_attachments fk_rails_c3b3935057; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments
    ADD CONSTRAINT fk_rails_c3b3935057 FOREIGN KEY (blob_id) REFERENCES public.active_storage_blobs(id);


--
-- Name: leads fk_rails_d3d4d33d8d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.leads
    ADD CONSTRAINT fk_rails_d3d4d33d8d FOREIGN KEY (instagram_conversation_id) REFERENCES public.instagram_conversations(id) ON DELETE CASCADE;


--
-- Name: dispositions fk_rails_dbe0574ab2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dispositions
    ADD CONSTRAINT fk_rails_dbe0574ab2 FOREIGN KEY (status_id) REFERENCES public.statuses(id);


--
-- Name: instagram_comments fk_rails_e26b1597a5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_comments
    ADD CONSTRAINT fk_rails_e26b1597a5 FOREIGN KEY (status_id) REFERENCES public.statuses(id);


--
-- Name: customer_items fk_rails_e423f08a31; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.customer_items
    ADD CONSTRAINT fk_rails_e423f08a31 FOREIGN KEY (lead_id) REFERENCES public.leads(id) ON DELETE SET NULL;


--
-- Name: customer_items fk_rails_f2a3401ffe; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.customer_items
    ADD CONSTRAINT fk_rails_f2a3401ffe FOREIGN KEY (instagram_conversation_id) REFERENCES public.instagram_conversations(id) ON DELETE CASCADE;


--
-- Name: instagram_messages fk_rails_f4e55626fb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_messages
    ADD CONSTRAINT fk_rails_f4e55626fb FOREIGN KEY (instagram_conversation_id) REFERENCES public.instagram_conversations(id);


--
-- Name: instagram_comments fk_rails_f92d313707; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_comments
    ADD CONSTRAINT fk_rails_f92d313707 FOREIGN KEY (instagram_contact_id) REFERENCES public.instagram_contacts(id);


--
-- Name: instagram_conversations fk_rails_f9bb9bb681; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instagram_conversations
    ADD CONSTRAINT fk_rails_f9bb9bb681 FOREIGN KEY (status_id) REFERENCES public.statuses(id);


--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20261230220000'),
('20261230200000'),
('20261230180000'),
('20261230160000'),
('20261230120000'),
('20261229160000'),
('20261229140000'),
('20261220150000'),
('20261217120000'),
('20261217100000'),
('20261216190000'),
('20261216180000'),
('20261216170000'),
('20261216160000'),
('20261216150000'),
('20261216140100'),
('20261216140000'),
('20261216130000'),
('20261216120000'),
('20261216110000'),
('20261216100000'),
('20261216090000'),
('20261215090700'),
('20261215090600'),
('20261215090500'),
('20261215090400'),
('20261215090300'),
('20261215090200'),
('20261215090100'),
('20261215090000'),
('20261214140000'),
('20261214130000'),
('20261214121000'),
('20261214120000'),
('20260607000000'),
('20260511120000'),
('20260510120000'),
('20260503230000'),
('20260503161000'),
('20260503160000'),
('20260419223000'),
('20260419190000'),
('20260419120000'),
('20260415233000'),
('20260405154000'),
('20260405153000'),
('20260405120000'),
('20260328191500'),
('20260328143000'),
('20260314214950'),
('20260314120000'),
('20260311190000'),
('20260311183000'),
('20260311170000'),
('20260311153000'),
('20260311142000'),
('20260311134000'),
('20260311131500'),
('20260311123000'),
('20260311101000'),
('20260311090000'),
('20260310173000'),
('20240521000006'),
('20240521000005'),
('20240521000004'),
('20240521000001');

