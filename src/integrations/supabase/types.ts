export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[]

export type Database = {
  
  "graphql_public": {
          Tables: {
            [_ in never]: never
          }
          Views: {
            [_ in never]: never
          }
          Functions: {
            "graphql":
{ Args: { "extensions"?: Json,"operationName"?: string,"query"?: string,"variables"?: Json }; Returns: Json
                           }
          }
          Enums: {
            [_ in never]: never
          }
          CompositeTypes: {
            [_ in never]: never
          }
        },"public": {
          Tables: {
            "activity_events": {
                  Row: {
                    "actor_id": string | null,"category": string,"classroom_id": string | null,"cohort_id": string | null,"created_at": string,"details": NonNullable<Json>,"entity_id": string | null,"entity_type": string,"event_type": string,"hub_id": string,"id": string,"summary": string
                  }
                  Insert: {
                    "actor_id"?: string | null,"category": string,"classroom_id"?: string | null,"cohort_id"?: string | null,"created_at"?: string,"details"?: NonNullable<Json>,"entity_id"?: string | null,"entity_type": string,"event_type": string,"hub_id": string,"id"?: string,"summary": string
                  }
                  Update: {
                    "actor_id"?: string | null,"category"?: string,"classroom_id"?: string | null,"cohort_id"?: string | null,"created_at"?: string,"details"?: NonNullable<Json>,"entity_id"?: string | null,"entity_type"?: string,"event_type"?: string,"hub_id"?: string,"id"?: string,"summary"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "activity_events_hub_id_classroom_id_fkey"
      columns: ["hub_id","classroom_id"]
isOneToOne: false
      referencedRelation: "classrooms"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "activity_events_hub_id_cohort_id_fkey"
      columns: ["hub_id","cohort_id"]
isOneToOne: false
      referencedRelation: "cohorts"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "activity_events_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"activity_report_viewers": {
                  Row: {
                    "created_at": string,"granted_by": string | null,"hub_id": string,"id": string,"user_id": string
                  }
                  Insert: {
                    "created_at"?: string,"granted_by"?: string | null,"hub_id": string,"id"?: string,"user_id": string
                  }
                  Update: {
                    "created_at"?: string,"granted_by"?: string | null,"hub_id"?: string,"id"?: string,"user_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "activity_report_viewers_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"assignment_resources": {
                  Row: {
                    "assignment_id": string,"created_at": string,"file_url": string | null,"hub_id": string,"id": string,"resource_type": string,"title": string
                  }
                  Insert: {
                    "assignment_id": string,"created_at"?: string,"file_url"?: string | null,"hub_id": string,"id"?: string,"resource_type"?: string,"title": string
                  }
                  Update: {
                    "assignment_id"?: string,"created_at"?: string,"file_url"?: string | null,"hub_id"?: string,"id"?: string,"resource_type"?: string,"title"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "assignment_resources_hub_id_assignment_id_fkey"
      columns: ["hub_id","assignment_id"]
isOneToOne: false
      referencedRelation: "assignments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "assignment_resources_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"assignment_submissions": {
                  Row: {
                    "assignment_id": string,"classroom_id": string,"created_at": string,"enrollment_id": string | null,"feedback": string | null,"file_url": string | null,"grade": string | null,"graded_at": string | null,"graded_by": string | null,"hub_id": string,"id": string,"image_url": string | null,"link_url": string | null,"score": number | null,"status": string,"student_id": string,"submission_text": string | null,"submitted_at": string | null
                  }
                  Insert: {
                    "assignment_id": string,"classroom_id": string,"created_at"?: string,"enrollment_id"?: string | null,"feedback"?: string | null,"file_url"?: string | null,"grade"?: string | null,"graded_at"?: string | null,"graded_by"?: string | null,"hub_id": string,"id"?: string,"image_url"?: string | null,"link_url"?: string | null,"score"?: number | null,"status"?: string,"student_id": string,"submission_text"?: string | null,"submitted_at"?: string | null
                  }
                  Update: {
                    "assignment_id"?: string,"classroom_id"?: string,"created_at"?: string,"enrollment_id"?: string | null,"feedback"?: string | null,"file_url"?: string | null,"grade"?: string | null,"graded_at"?: string | null,"graded_by"?: string | null,"hub_id"?: string,"id"?: string,"image_url"?: string | null,"link_url"?: string | null,"score"?: number | null,"status"?: string,"student_id"?: string,"submission_text"?: string | null,"submitted_at"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "assignment_submissions_hub_id_assignment_id_fkey"
      columns: ["hub_id","assignment_id"]
isOneToOne: false
      referencedRelation: "assignments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "assignment_submissions_hub_id_classroom_id_assignment_id_fkey"
      columns: ["hub_id","classroom_id","assignment_id"]
isOneToOne: false
      referencedRelation: "assignments"
      referencedColumns: ["hub_id","classroom_id","id"]
    },{
      foreignKeyName: "assignment_submissions_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "assignment_submissions_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "assignment_submissions_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"assignments": {
                  Row: {
                    "classroom_id": string,"cohort_id": string | null,"created_at": string,"created_by": string | null,"curriculum_lesson_id": string | null,"due_date": string | null,"hub_id": string,"id": string,"instructions": string | null,"lesson_id": string | null,"max_score": number | null,"pass_score": number | null,"status": string,"title": string,"unit_id": string | null,"updated_at": string,"is_capstone": boolean,
                  }
                  Insert: {
                    "classroom_id": string,"cohort_id"?: string | null,"created_at"?: string,"created_by"?: string | null,"curriculum_lesson_id"?: string | null,"due_date"?: string | null,"hub_id": string,"id"?: string,"instructions"?: string | null,"lesson_id"?: string | null,"max_score"?: number | null,"pass_score"?: number | null,"status"?: string,"title": string,"unit_id"?: string | null,"updated_at"?: string,"is_capstone"?: boolean,
                  }
                  Update: {
                    "classroom_id"?: string,"cohort_id"?: string | null,"created_at"?: string,"created_by"?: string | null,"curriculum_lesson_id"?: string | null,"due_date"?: string | null,"hub_id"?: string,"id"?: string,"instructions"?: string | null,"lesson_id"?: string | null,"max_score"?: number | null,"pass_score"?: number | null,"status"?: string,"title"?: string,"unit_id"?: string | null,"updated_at"?: string,"is_capstone"?: boolean,
                  }
                  Relationships: [
                    {
      foreignKeyName: "assignments_hub_id_classroom_id_fkey"
      columns: ["hub_id","classroom_id"]
isOneToOne: false
      referencedRelation: "classrooms"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "assignments_hub_id_cohort_id_fkey"
      columns: ["hub_id","cohort_id"]
isOneToOne: false
      referencedRelation: "cohorts"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "assignments_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "assignments_hub_id_unit_id_fkey"
      columns: ["hub_id","unit_id"]
isOneToOne: false
      referencedRelation: "units"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"attendance_records": {
                  Row: {
                    "attendance_status": string,"classroom_id": string,"cohort_id": string | null,"distance_metres": number | null,"enrollment_id": string | null,"geofence_passed": boolean | null,"hub_id": string,"id": string,"lesson_id": string | null,"marked_at": string,"method": string,"schedule_id": string | null,"session_id": string,"student_id": string,"student_lat": number | null,"student_lng": number | null
                  }
                  Insert: {
                    "attendance_status"?: string,"classroom_id": string,"cohort_id"?: string | null,"distance_metres"?: number | null,"enrollment_id"?: string | null,"geofence_passed"?: boolean | null,"hub_id": string,"id"?: string,"lesson_id"?: string | null,"marked_at"?: string,"method"?: string,"schedule_id"?: string | null,"session_id": string,"student_id": string,"student_lat"?: number | null,"student_lng"?: number | null
                  }
                  Update: {
                    "attendance_status"?: string,"classroom_id"?: string,"cohort_id"?: string | null,"distance_metres"?: number | null,"enrollment_id"?: string | null,"geofence_passed"?: boolean | null,"hub_id"?: string,"id"?: string,"lesson_id"?: string | null,"marked_at"?: string,"method"?: string,"schedule_id"?: string | null,"session_id"?: string,"student_id"?: string,"student_lat"?: number | null,"student_lng"?: number | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "attendance_records_hub_id_classroom_id_session_id_fkey"
      columns: ["hub_id","classroom_id","session_id"]
isOneToOne: false
      referencedRelation: "attendance_sessions"
      referencedColumns: ["hub_id","classroom_id","id"]
    },{
      foreignKeyName: "attendance_records_hub_id_cohort_id_fkey"
      columns: ["hub_id","cohort_id"]
isOneToOne: false
      referencedRelation: "cohorts"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "attendance_records_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "attendance_records_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "attendance_records_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "attendance_records_hub_id_schedule_id_fkey"
      columns: ["hub_id","schedule_id"]
isOneToOne: false
      referencedRelation: "schedules"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "attendance_records_hub_id_session_id_fkey"
      columns: ["hub_id","session_id"]
isOneToOne: false
      referencedRelation: "attendance_sessions"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"attendance_sessions": {
                  Row: {
                    "classroom_id": string,"closed_at": string | null,"code": string,"code_expires_at": string,"cohort_id": string | null,"created_at": string,"duration_mins": number,"generated_by": string | null,"hub_id": string,"id": string,"late_after_mins": number,"lesson_id": string | null,"schedule_id": string | null,"status": string
                  }
                  Insert: {
                    "classroom_id": string,"closed_at"?: string | null,"code": string,"code_expires_at": string,"cohort_id"?: string | null,"created_at"?: string,"duration_mins"?: number,"generated_by"?: string | null,"hub_id": string,"id"?: string,"late_after_mins"?: number,"lesson_id"?: string | null,"schedule_id"?: string | null,"status"?: string
                  }
                  Update: {
                    "classroom_id"?: string,"closed_at"?: string | null,"code"?: string,"code_expires_at"?: string,"cohort_id"?: string | null,"created_at"?: string,"duration_mins"?: number,"generated_by"?: string | null,"hub_id"?: string,"id"?: string,"late_after_mins"?: number,"lesson_id"?: string | null,"schedule_id"?: string | null,"status"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "attendance_sessions_hub_id_classroom_id_fkey"
      columns: ["hub_id","classroom_id"]
isOneToOne: false
      referencedRelation: "classrooms"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "attendance_sessions_hub_id_cohort_id_fkey"
      columns: ["hub_id","cohort_id"]
isOneToOne: false
      referencedRelation: "cohorts"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "attendance_sessions_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "attendance_sessions_hub_id_schedule_id_fkey"
      columns: ["hub_id","schedule_id"]
isOneToOne: false
      referencedRelation: "schedules"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"audit_logs": {
                  Row: {
                    "action": string,"created_at": string,"details": Json | null,"entity_id": string | null,"entity_type": string,"hub_id": string,"id": string,"user_id": string | null
                  }
                  Insert: {
                    "action": string,"created_at"?: string,"details"?: Json | null,"entity_id"?: string | null,"entity_type": string,"hub_id": string,"id"?: string,"user_id"?: string | null
                  }
                  Update: {
                    "action"?: string,"created_at"?: string,"details"?: Json | null,"entity_id"?: string | null,"entity_type"?: string,"hub_id"?: string,"id"?: string,"user_id"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "audit_logs_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"bank_accounts": {
                  Row: {
                    "account_name": string | null,"account_number": string,"active": boolean,"bank_name": string | null,"created_at": string,"hub_id": string,"id": string,"label": string | null,"statement_format": string | null
                  }
                  Insert: {
                    "account_name"?: string | null,"account_number": string,"active"?: boolean,"bank_name"?: string | null,"created_at"?: string,"hub_id": string,"id"?: string,"label"?: string | null,"statement_format"?: string | null
                  }
                  Update: {
                    "account_name"?: string | null,"account_number"?: string,"active"?: boolean,"bank_name"?: string | null,"created_at"?: string,"hub_id"?: string,"id"?: string,"label"?: string | null,"statement_format"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "bank_accounts_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"bank_transactions": {
                  Row: {
                    "account_number": string,"amount": number,"balance_after": number | null,"hub_id": string,"id": string,"imported_at": string,"kind": string,"narration": string | null,"occurred_at": string,"payer": string | null,"statement_source": string | null,"transaction_ref": string
                  }
                  Insert: {
                    "account_number": string,"amount": number,"balance_after"?: number | null,"hub_id": string,"id"?: string,"imported_at"?: string,"kind"?: string,"narration"?: string | null,"occurred_at": string,"payer"?: string | null,"statement_source"?: string | null,"transaction_ref": string
                  }
                  Update: {
                    "account_number"?: string,"amount"?: number,"balance_after"?: number | null,"hub_id"?: string,"id"?: string,"imported_at"?: string,"kind"?: string,"narration"?: string | null,"occurred_at"?: string,"payer"?: string | null,"statement_source"?: string | null,"transaction_ref"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "bank_transactions_hub_id_account_number_fkey"
      columns: ["hub_id","account_number"]
isOneToOne: false
      referencedRelation: "bank_accounts"
      referencedColumns: ["hub_id","account_number"]
    },{
      foreignKeyName: "bank_transactions_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"calendar_feed_tokens": {
                  Row: {
                    "created_at": string,"hub_id": string,"id": string,"last_accessed_at": string | null,"token": string,"user_id": string
                  }
                  Insert: {
                    "created_at"?: string,"hub_id": string,"id"?: string,"last_accessed_at"?: string | null,"token": string,"user_id": string
                  }
                  Update: {
                    "created_at"?: string,"hub_id"?: string,"id"?: string,"last_accessed_at"?: string | null,"token"?: string,"user_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "calendar_feed_tokens_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"certificate_requests": {
                  Row: {
                    "certificate_id": string | null,"decided_at": string | null,"decided_by": string | null,"decision_note": string | null,"enrollment_id": string,"hub_id": string,"id": string,"note": string | null,"requested_at": string,"requested_by": string | null,"status": string,"student_name": string
                  }
                  Insert: {
                    "certificate_id"?: string | null,"decided_at"?: string | null,"decided_by"?: string | null,"decision_note"?: string | null,"enrollment_id": string,"hub_id": string,"id"?: string,"note"?: string | null,"requested_at"?: string,"requested_by"?: string | null,"status"?: string,"student_name": string
                  }
                  Update: {
                    "certificate_id"?: string | null,"decided_at"?: string | null,"decided_by"?: string | null,"decision_note"?: string | null,"enrollment_id"?: string,"hub_id"?: string,"id"?: string,"note"?: string | null,"requested_at"?: string,"requested_by"?: string | null,"status"?: string,"student_name"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "certificate_requests_hub_id_certificate_id_fkey"
      columns: ["hub_id","certificate_id"]
isOneToOne: false
      referencedRelation: "certificates"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "certificate_requests_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "certificate_requests_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "certificate_requests_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"certificates": {
                  Row: {
                    "code": string,"cohort_id": string | null,"cohort_label": string | null,"completed_on": string | null,"emailed_at": string | null,"enrollment_id": string,"fee_override_reason": string | null,"hub_id": string,"id": string,"issued_at": string,"issued_by": string | null,"issued_by_name": string | null,"program_name": string,"request_id": string | null,"revoke_reason": string | null,"revoked_at": string | null,"revoked_by": string | null,"student_id": string | null,"student_name": string,"completion_override_reason": string | null,
                  }
                  Insert: {
                    "code": string,"cohort_id"?: string | null,"cohort_label"?: string | null,"completed_on"?: string | null,"emailed_at"?: string | null,"enrollment_id": string,"fee_override_reason"?: string | null,"hub_id": string,"id"?: string,"issued_at"?: string,"issued_by"?: string | null,"issued_by_name"?: string | null,"program_name": string,"request_id"?: string | null,"revoke_reason"?: string | null,"revoked_at"?: string | null,"revoked_by"?: string | null,"student_id"?: string | null,"student_name": string,"completion_override_reason"?: string | null,
                  }
                  Update: {
                    "code"?: string,"cohort_id"?: string | null,"cohort_label"?: string | null,"completed_on"?: string | null,"emailed_at"?: string | null,"enrollment_id"?: string,"fee_override_reason"?: string | null,"hub_id"?: string,"id"?: string,"issued_at"?: string,"issued_by"?: string | null,"issued_by_name"?: string | null,"program_name"?: string,"request_id"?: string | null,"revoke_reason"?: string | null,"revoked_at"?: string | null,"revoked_by"?: string | null,"student_id"?: string | null,"student_name"?: string,"completion_override_reason"?: string | null,
                  }
                  Relationships: [
                    {
      foreignKeyName: "certificates_hub_id_cohort_id_fkey"
      columns: ["hub_id","cohort_id"]
isOneToOne: false
      referencedRelation: "cohorts"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "certificates_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "certificates_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "certificates_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "certificates_request_fkey"
      columns: ["hub_id","request_id"]
isOneToOne: false
      referencedRelation: "certificate_requests"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"classroom_permissions": {
                  Row: {
                    "can_create_assignments": boolean,"can_create_lessons": boolean,"can_edit_cohorts": boolean,"can_schedule": boolean,"can_start_attendance": boolean,"can_view_students": boolean,"classroom_staff_id": string,"hub_id": string,"id": string
                  }
                  Insert: {
                    "can_create_assignments"?: boolean,"can_create_lessons"?: boolean,"can_edit_cohorts"?: boolean,"can_schedule"?: boolean,"can_start_attendance"?: boolean,"can_view_students"?: boolean,"classroom_staff_id": string,"hub_id": string,"id"?: string
                  }
                  Update: {
                    "can_create_assignments"?: boolean,"can_create_lessons"?: boolean,"can_edit_cohorts"?: boolean,"can_schedule"?: boolean,"can_start_attendance"?: boolean,"can_view_students"?: boolean,"classroom_staff_id"?: string,"hub_id"?: string,"id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "classroom_permissions_hub_id_classroom_staff_id_fkey"
      columns: ["hub_id","classroom_staff_id"]
isOneToOne: true
      referencedRelation: "classroom_staff"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "classroom_permissions_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"classroom_staff": {
                  Row: {
                    "assigned_at": string,"assigned_by": string | null,"classroom_id": string,"hub_id": string,"id": string,"staff_id": string,"staff_type": string,"status": string,"user_id": string | null
                  }
                  Insert: {
                    "assigned_at"?: string,"assigned_by"?: string | null,"classroom_id": string,"hub_id": string,"id"?: string,"staff_id": string,"staff_type"?: string,"status"?: string,"user_id"?: string | null
                  }
                  Update: {
                    "assigned_at"?: string,"assigned_by"?: string | null,"classroom_id"?: string,"hub_id"?: string,"id"?: string,"staff_id"?: string,"staff_type"?: string,"status"?: string,"user_id"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "classroom_staff_hub_id_classroom_id_fkey"
      columns: ["hub_id","classroom_id"]
isOneToOne: false
      referencedRelation: "classrooms"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "classroom_staff_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "classroom_staff_hub_id_staff_id_fkey"
      columns: ["hub_id","staff_id"]
isOneToOne: false
      referencedRelation: "staff"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"classroom_students": {
                  Row: {
                    "classroom_id": string,"enrollment_id": string | null,"hub_id": string,"id": string,"joined_at": string,"student_id": string
                  }
                  Insert: {
                    "classroom_id": string,"enrollment_id"?: string | null,"hub_id": string,"id"?: string,"joined_at"?: string,"student_id": string
                  }
                  Update: {
                    "classroom_id"?: string,"enrollment_id"?: string | null,"hub_id"?: string,"id"?: string,"joined_at"?: string,"student_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "classroom_students_hub_id_classroom_id_fkey"
      columns: ["hub_id","classroom_id"]
isOneToOne: false
      referencedRelation: "classrooms"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "classroom_students_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "classroom_students_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "classroom_students_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"classrooms": {
                  Row: {
                    "attendance_radius_metres": number,"created_at": string,"created_by": string | null,"description": string | null,"geofencing_enabled": boolean,"gps_lat": number | null,"gps_lng": number | null,"hub_id": string,"id": string,"location": string | null,"name": string,"program_id": string | null,"status": string,"updated_at": string
                  }
                  Insert: {
                    "attendance_radius_metres"?: number,"created_at"?: string,"created_by"?: string | null,"description"?: string | null,"geofencing_enabled"?: boolean,"gps_lat"?: number | null,"gps_lng"?: number | null,"hub_id": string,"id"?: string,"location"?: string | null,"name": string,"program_id"?: string | null,"status"?: string,"updated_at"?: string
                  }
                  Update: {
                    "attendance_radius_metres"?: number,"created_at"?: string,"created_by"?: string | null,"description"?: string | null,"geofencing_enabled"?: boolean,"gps_lat"?: number | null,"gps_lng"?: number | null,"hub_id"?: string,"id"?: string,"location"?: string | null,"name"?: string,"program_id"?: string | null,"status"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "classrooms_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "classrooms_hub_id_program_id_fkey"
      columns: ["hub_id","program_id"]
isOneToOne: false
      referencedRelation: "programs"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"cohort_announcements": {
                  Row: {
                    "author_id": string | null,"body": string,"cohort_id": string,"created_at": string,"hub_id": string,"id": string,"pinned": boolean,"title": string,"updated_at": string
                  }
                  Insert: {
                    "author_id"?: string | null,"body": string,"cohort_id": string,"created_at"?: string,"hub_id"?: string,"id"?: string,"pinned"?: boolean,"title": string,"updated_at"?: string
                  }
                  Update: {
                    "author_id"?: string | null,"body"?: string,"cohort_id"?: string,"created_at"?: string,"hub_id"?: string,"id"?: string,"pinned"?: boolean,"title"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "cohort_announcements_hub_id_cohort_id_fkey"
      columns: ["hub_id","cohort_id"]
isOneToOne: false
      referencedRelation: "cohorts"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"cohort_students": {
                  Row: {
                    "auto_graduation_status": string,"cohort_id": string,"enrollment_id": string | null,"final_graduation_status": string | null,"graduation_override": string | null,"graduation_override_at": string | null,"graduation_override_by": string | null,"graduation_override_reason": string | null,"hub_id": string,"id": string,"joined_at": string,"status": string,"student_id": string
                  }
                  Insert: {
                    "auto_graduation_status"?: string,"cohort_id": string,"enrollment_id"?: string | null,"final_graduation_status"?: never,"graduation_override"?: string | null,"graduation_override_at"?: string | null,"graduation_override_by"?: string | null,"graduation_override_reason"?: string | null,"hub_id": string,"id"?: string,"joined_at"?: string,"status"?: string,"student_id": string
                  }
                  Update: {
                    "auto_graduation_status"?: string,"cohort_id"?: string,"enrollment_id"?: string | null,"final_graduation_status"?: never,"graduation_override"?: string | null,"graduation_override_at"?: string | null,"graduation_override_by"?: string | null,"graduation_override_reason"?: string | null,"hub_id"?: string,"id"?: string,"joined_at"?: string,"status"?: string,"student_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "cohort_students_hub_id_cohort_id_fkey"
      columns: ["hub_id","cohort_id"]
isOneToOne: false
      referencedRelation: "cohorts"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "cohort_students_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "cohort_students_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "cohort_students_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"cohorts": {
                  Row: {
                    "session_id": string | null,"track_level": string | null,"capacity": number | null,"classroom_id": string | null,"cohort_label": string,"created_at": string,"end_date": string | null,"hub_id": string,"id": string,"primary_tutor_id": string | null,"program_id": string,"scope_id": string | null,"scope_type": string | null,"start_date": string | null,"status": string,"updated_at": string
                  }
                  Insert: {
                    "session_id"?: string | null,"track_level"?: string | null,"capacity"?: number | null,"classroom_id"?: string | null,"cohort_label": string,"created_at"?: string,"end_date"?: string | null,"hub_id": string,"id"?: string,"primary_tutor_id"?: string | null,"program_id": string,"scope_id"?: string | null,"scope_type"?: string | null,"start_date"?: string | null,"status"?: string,"updated_at"?: string
                  }
                  Update: {
                    "session_id"?: string | null,"track_level"?: string | null,"capacity"?: number | null,"classroom_id"?: string | null,"cohort_label"?: string,"created_at"?: string,"end_date"?: string | null,"hub_id"?: string,"id"?: string,"primary_tutor_id"?: string | null,"program_id"?: string,"scope_id"?: string | null,"scope_type"?: string | null,"start_date"?: string | null,"status"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "cohorts_hub_id_classroom_id_fkey"
      columns: ["hub_id","classroom_id"]
isOneToOne: false
      referencedRelation: "classrooms"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "cohorts_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "cohorts_hub_id_primary_tutor_id_fkey"
      columns: ["hub_id","primary_tutor_id"]
isOneToOne: false
      referencedRelation: "staff"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "cohorts_hub_id_program_id_fkey"
      columns: ["hub_id","program_id"]
isOneToOne: false
      referencedRelation: "programs"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"crm_leads": {
                  Row: {
                    "consent_source": string | null,"consented_at": string | null,"converted_at": string | null,"created_at": string,"email": string | null,"enrollment_id": string | null,"full_name": string,"hub_id": string,"id": string,"lifecycle_status": string,"marketing_consent": boolean,"next_follow_up_at": string | null,"normalized_email": string | null,"owner_id": string | null,"phone": string | null,"program_interest_id": string | null,"qualification": string,"qualification_override": string | null,"qualification_override_reason": string | null,"referral_detail": string | null,"score": number,"source_detail": string | null,"source_id": string | null,"suppressed_at": string | null,"suppression_reason": string | null,"updated_at": string,"utm_campaign": string | null,"utm_content": string | null,"utm_medium": string | null,"utm_source": string | null
                  }
                  Insert: {
                    "consent_source"?: string | null,"consented_at"?: string | null,"converted_at"?: string | null,"created_at"?: string,"email"?: string | null,"enrollment_id"?: string | null,"full_name": string,"hub_id": string,"id"?: string,"lifecycle_status"?: string,"marketing_consent"?: boolean,"next_follow_up_at"?: string | null,"normalized_email"?: never,"owner_id"?: string | null,"phone"?: string | null,"program_interest_id"?: string | null,"qualification"?: string,"qualification_override"?: string | null,"qualification_override_reason"?: string | null,"referral_detail"?: string | null,"score"?: number,"source_detail"?: string | null,"source_id"?: string | null,"suppressed_at"?: string | null,"suppression_reason"?: string | null,"updated_at"?: string,"utm_campaign"?: string | null,"utm_content"?: string | null,"utm_medium"?: string | null,"utm_source"?: string | null
                  }
                  Update: {
                    "consent_source"?: string | null,"consented_at"?: string | null,"converted_at"?: string | null,"created_at"?: string,"email"?: string | null,"enrollment_id"?: string | null,"full_name"?: string,"hub_id"?: string,"id"?: string,"lifecycle_status"?: string,"marketing_consent"?: boolean,"next_follow_up_at"?: string | null,"normalized_email"?: never,"owner_id"?: string | null,"phone"?: string | null,"program_interest_id"?: string | null,"qualification"?: string,"qualification_override"?: string | null,"qualification_override_reason"?: string | null,"referral_detail"?: string | null,"score"?: number,"source_detail"?: string | null,"source_id"?: string | null,"suppressed_at"?: string | null,"suppression_reason"?: string | null,"updated_at"?: string,"utm_campaign"?: string | null,"utm_content"?: string | null,"utm_medium"?: string | null,"utm_source"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "crm_leads_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "crm_leads_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "crm_leads_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "crm_leads_hub_id_program_interest_id_fkey"
      columns: ["hub_id","program_interest_id"]
isOneToOne: false
      referencedRelation: "programs"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "crm_leads_hub_id_source_id_fkey"
      columns: ["hub_id","source_id"]
isOneToOne: false
      referencedRelation: "lead_sources"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"curricula": {
                  Row: {
                    "classroom_id": string,"created_at": string,"created_by": string | null,"description": string | null,"hub_id": string,"id": string,"title": string,"updated_at": string
                  }
                  Insert: {
                    "classroom_id": string,"created_at"?: string,"created_by"?: string | null,"description"?: string | null,"hub_id": string,"id"?: string,"title": string,"updated_at"?: string
                  }
                  Update: {
                    "classroom_id"?: string,"created_at"?: string,"created_by"?: string | null,"description"?: string | null,"hub_id"?: string,"id"?: string,"title"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "curricula_hub_id_classroom_id_fkey"
      columns: ["hub_id","classroom_id"]
isOneToOne: false
      referencedRelation: "classrooms"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "curricula_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"custom_fields": {
                  Row: {
                    "active": boolean,"created_at": string,"field_type": string,"hub_id": string,"id": string,"key": string,"label": string,"options": Json | null,"required": boolean,"sort_order": number,"visible_to_organization": boolean,"visible_to_student": boolean
                  }
                  Insert: {
                    "active"?: boolean,"created_at"?: string,"field_type"?: string,"hub_id": string,"id"?: string,"key": string,"label": string,"options"?: Json | null,"required"?: boolean,"sort_order"?: number,"visible_to_organization"?: boolean,"visible_to_student"?: boolean
                  }
                  Update: {
                    "active"?: boolean,"created_at"?: string,"field_type"?: string,"hub_id"?: string,"id"?: string,"key"?: string,"label"?: string,"options"?: Json | null,"required"?: boolean,"sort_order"?: number,"visible_to_organization"?: boolean,"visible_to_student"?: boolean
                  }
                  Relationships: [
                    {
      foreignKeyName: "custom_fields_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"dropout_cases": {
                  Row: {
                    "choice_note": string | null,"chosen_at": string | null,"classroom_id": string | null,"cohort_id": string,"detected_at": string,"enrollment_id": string,"hub_id": string,"id": string,"last_attended_at": string | null,"last_messaged_at": string | null,"messages_sent": number,"next_cohort_id": string | null,"resolution_note": string | null,"resolved_at": string | null,"resolved_by": string | null,"status": string,"student_id": string,"token": string,"_can_manage_dropout": boolean | null,"_dropout_staff": (string)[] | null
                  }
                  Insert: {
                    "choice_note"?: string | null,"chosen_at"?: string | null,"classroom_id"?: string | null,"cohort_id": string,"detected_at"?: string,"enrollment_id": string,"hub_id": string,"id"?: string,"last_attended_at"?: string | null,"last_messaged_at"?: string | null,"messages_sent"?: number,"next_cohort_id"?: string | null,"resolution_note"?: string | null,"resolved_at"?: string | null,"resolved_by"?: string | null,"status"?: string,"student_id": string,"token"?: string
                  }
                  Update: {
                    "choice_note"?: string | null,"chosen_at"?: string | null,"classroom_id"?: string | null,"cohort_id"?: string,"detected_at"?: string,"enrollment_id"?: string,"hub_id"?: string,"id"?: string,"last_attended_at"?: string | null,"last_messaged_at"?: string | null,"messages_sent"?: number,"next_cohort_id"?: string | null,"resolution_note"?: string | null,"resolved_at"?: string | null,"resolved_by"?: string | null,"status"?: string,"student_id"?: string,"token"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "dropout_cases_hub_id_classroom_id_fkey"
      columns: ["hub_id","classroom_id"]
isOneToOne: false
      referencedRelation: "classrooms"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "dropout_cases_hub_id_cohort_id_fkey"
      columns: ["hub_id","cohort_id"]
isOneToOne: false
      referencedRelation: "cohorts"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "dropout_cases_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "dropout_cases_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "dropout_cases_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "dropout_cases_hub_id_next_cohort_id_fkey"
      columns: ["hub_id","next_cohort_id"]
isOneToOne: false
      referencedRelation: "cohorts"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"email_contacts": {
                  Row: {
                    "created_at": string,"created_by": string | null,"email": string,"full_name": string | null,"hub_id": string,"id": string,"list_name": string,"normalized_email": string | null,"source": string
                  }
                  Insert: {
                    "created_at"?: string,"created_by"?: string | null,"email": string,"full_name"?: string | null,"hub_id": string,"id"?: string,"list_name"?: string,"normalized_email"?: never,"source"?: string
                  }
                  Update: {
                    "created_at"?: string,"created_by"?: string | null,"email"?: string,"full_name"?: string | null,"hub_id"?: string,"id"?: string,"list_name"?: string,"normalized_email"?: never,"source"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "email_contacts_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"email_digest_deliveries": {
                  Row: {
                    "attempts": number,"bounced_at": string | null,"claimed_at": string | null,"clicked_at": string | null,"complained_at": string | null,"created_at": string,"delivered_at": string | null,"digest_id": string,"error_message": string | null,"full_name": string | null,"hub_id": string,"id": string,"normalized_email": string,"opened_at": string | null,"provider_message_id": string | null,"recipient_kind": string,"sent_at": string | null,"status": string
                  }
                  Insert: {
                    "attempts"?: number,"bounced_at"?: string | null,"claimed_at"?: string | null,"clicked_at"?: string | null,"complained_at"?: string | null,"created_at"?: string,"delivered_at"?: string | null,"digest_id": string,"error_message"?: string | null,"full_name"?: string | null,"hub_id": string,"id"?: string,"normalized_email": string,"opened_at"?: string | null,"provider_message_id"?: string | null,"recipient_kind": string,"sent_at"?: string | null,"status"?: string
                  }
                  Update: {
                    "attempts"?: number,"bounced_at"?: string | null,"claimed_at"?: string | null,"clicked_at"?: string | null,"complained_at"?: string | null,"created_at"?: string,"delivered_at"?: string | null,"digest_id"?: string,"error_message"?: string | null,"full_name"?: string | null,"hub_id"?: string,"id"?: string,"normalized_email"?: string,"opened_at"?: string | null,"provider_message_id"?: string | null,"recipient_kind"?: string,"sent_at"?: string | null,"status"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "email_digest_deliveries_hub_id_digest_id_fkey"
      columns: ["hub_id","digest_id"]
isOneToOne: false
      referencedRelation: "email_digests"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "email_digest_deliveries_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"email_digest_settings": {
                  Row: {
                    "contact_lists": (string)[],"enabled": boolean,"excluded_lead_statuses": (string)[],"hub_id": string,"id": string,"include_contacts": boolean,"include_leads": boolean,"staff_ids": (string)[],"updated_at": string,"updated_by": string | null
                  }
                  Insert: {
                    "contact_lists"?: (string)[],"enabled"?: boolean,"excluded_lead_statuses"?: (string)[],"hub_id": string,"id"?: string,"include_contacts"?: boolean,"include_leads"?: boolean,"staff_ids"?: (string)[],"updated_at"?: string,"updated_by"?: string | null
                  }
                  Update: {
                    "contact_lists"?: (string)[],"enabled"?: boolean,"excluded_lead_statuses"?: (string)[],"hub_id"?: string,"id"?: string,"include_contacts"?: boolean,"include_leads"?: boolean,"staff_ids"?: (string)[],"updated_at"?: string,"updated_by"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "email_digest_settings_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: true
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"email_digests": {
                  Row: {
                    "audience": Json | null,"body": string,"created_at": string,"created_by": string | null,"failed_count": number,"hub_id": string,"id": string,"recipient_count": number,"scheduled_for": string | null,"send_immediately": boolean,"sent_at": string | null,"sent_count": number,"status": string,"subject": string,"updated_at": string
                  }
                  Insert: {
                    "audience"?: Json | null,"body"?: string,"created_at"?: string,"created_by"?: string | null,"failed_count"?: number,"hub_id": string,"id"?: string,"recipient_count"?: number,"scheduled_for"?: string | null,"send_immediately"?: boolean,"sent_at"?: string | null,"sent_count"?: number,"status"?: string,"subject": string,"updated_at"?: string
                  }
                  Update: {
                    "audience"?: Json | null,"body"?: string,"created_at"?: string,"created_by"?: string | null,"failed_count"?: number,"hub_id"?: string,"id"?: string,"recipient_count"?: number,"scheduled_for"?: string | null,"send_immediately"?: boolean,"sent_at"?: string | null,"sent_count"?: number,"status"?: string,"subject"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "email_digests_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"email_suppressions": {
                  Row: {
                    "created_at": string,"hub_id": string,"id": string,"normalized_email": string,"reason": string,"source": string | null
                  }
                  Insert: {
                    "created_at"?: string,"hub_id": string,"id"?: string,"normalized_email": string,"reason"?: string,"source"?: string | null
                  }
                  Update: {
                    "created_at"?: string,"hub_id"?: string,"id"?: string,"normalized_email"?: string,"reason"?: string,"source"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "email_suppressions_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"enrollment_targets": {
                  Row: {
                    "created_at": string,"created_by": string | null,"hub_id": string,"id": string,"notes": string | null,"target_count": number,"target_month": string,"updated_at": string
                  }
                  Insert: {
                    "created_at"?: string,"created_by"?: string | null,"hub_id": string,"id"?: string,"notes"?: string | null,"target_count"?: number,"target_month": string,"updated_at"?: string
                  }
                  Update: {
                    "created_at"?: string,"created_by"?: string | null,"hub_id"?: string,"id"?: string,"notes"?: string | null,"target_count"?: number,"target_month"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "enrollment_targets_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"enrollments": {
                  Row: {
                    "privacy_consent_at": string | null,"privacy_consent_version": number | null,"address": string | null,"amount_paid": number,"cohort_id": string | null,"created_at": string,"email": string,"enrollment_status": string,"first_payment_date": string | null,"full_name": string,"guardian_contact_opt_in": boolean | null,"guardian_contact_opt_in_at": string | null,"guardian_name": string | null,"guardian_phone": string | null,"hub_id": string,"id": string,"last_payment_date": string | null,"organization_id": string | null,"outstanding_balance": number | null,"payment_evidence_url": string | null,"payment_status": string | null,"payment_type": string,"phone": string | null,"phone_normalized": string | null,"profile_requirements_version": number,"program_id": string,"total_amount": number,"updated_at": string,"user_id": string | null,"verification_status": string,"whatsapp_opt_in": boolean | null,"whatsapp_opt_in_at": string | null
                  }
                  Insert: {
                    "privacy_consent_at"?: string | null,"privacy_consent_version"?: number | null,"address"?: string | null,"amount_paid"?: number,"cohort_id"?: string | null,"created_at"?: string,"email": string,"enrollment_status"?: string,"first_payment_date"?: string | null,"full_name": string,"guardian_contact_opt_in"?: boolean | null,"guardian_contact_opt_in_at"?: string | null,"guardian_name"?: string | null,"guardian_phone"?: string | null,"hub_id": string,"id"?: string,"last_payment_date"?: string | null,"organization_id"?: string | null,"outstanding_balance"?: never,"payment_evidence_url"?: string | null,"payment_status"?: never,"payment_type"?: string,"phone"?: string | null,"phone_normalized"?: never,"profile_requirements_version"?: number,"program_id": string,"total_amount"?: number,"updated_at"?: string,"user_id"?: string | null,"verification_status"?: string,"whatsapp_opt_in"?: boolean | null,"whatsapp_opt_in_at"?: string | null
                  }
                  Update: {
                    "privacy_consent_at"?: string | null,"privacy_consent_version"?: number | null,"address"?: string | null,"amount_paid"?: number,"cohort_id"?: string | null,"created_at"?: string,"email"?: string,"enrollment_status"?: string,"first_payment_date"?: string | null,"full_name"?: string,"guardian_contact_opt_in"?: boolean | null,"guardian_contact_opt_in_at"?: string | null,"guardian_name"?: string | null,"guardian_phone"?: string | null,"hub_id"?: string,"id"?: string,"last_payment_date"?: string | null,"organization_id"?: string | null,"outstanding_balance"?: never,"payment_evidence_url"?: string | null,"payment_status"?: never,"payment_type"?: string,"phone"?: string | null,"phone_normalized"?: never,"profile_requirements_version"?: number,"program_id"?: string,"total_amount"?: number,"updated_at"?: string,"user_id"?: string | null,"verification_status"?: string,"whatsapp_opt_in"?: boolean | null,"whatsapp_opt_in_at"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "enrollments_cohort_fkey"
      columns: ["hub_id","cohort_id"]
isOneToOne: false
      referencedRelation: "cohorts"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "enrollments_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "enrollments_hub_id_organization_id_fkey"
      columns: ["hub_id","organization_id"]
isOneToOne: false
      referencedRelation: "organizations"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "enrollments_hub_id_program_id_fkey"
      columns: ["hub_id","program_id"]
isOneToOne: false
      referencedRelation: "programs"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"expenses": {
                  Row: {
                    "amount": number,"category": string,"created_at": string,"hub_id": string,"id": string,"notes": string | null,"payment_date": string,"payment_method": string | null,"payment_reference": string | null,"recorded_by": string | null,"updated_at": string,"vendor_name": string | null
                  }
                  Insert: {
                    "amount"?: number,"category": string,"created_at"?: string,"hub_id": string,"id"?: string,"notes"?: string | null,"payment_date"?: string,"payment_method"?: string | null,"payment_reference"?: string | null,"recorded_by"?: string | null,"updated_at"?: string,"vendor_name"?: string | null
                  }
                  Update: {
                    "amount"?: number,"category"?: string,"created_at"?: string,"hub_id"?: string,"id"?: string,"notes"?: string | null,"payment_date"?: string,"payment_method"?: string | null,"payment_reference"?: string | null,"recorded_by"?: string | null,"updated_at"?: string,"vendor_name"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "expenses_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"field_values": {
                  Row: {
                    "enrollment_id": string,"field_id": string,"hub_id": string,"id": string,"value": string | null
                  }
                  Insert: {
                    "enrollment_id": string,"field_id": string,"hub_id": string,"id"?: string,"value"?: string | null
                  }
                  Update: {
                    "enrollment_id"?: string,"field_id"?: string,"hub_id"?: string,"id"?: string,"value"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "field_values_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "field_values_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "field_values_hub_id_field_id_fkey"
      columns: ["hub_id","field_id"]
isOneToOne: false
      referencedRelation: "custom_fields"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "field_values_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"hub_counters": {
                  Row: {
                    "hub_id": string,"last_value": number,"name": string
                  }
                  Insert: {
                    "hub_id": string,"last_value"?: number,"name": string
                  }
                  Update: {
                    "hub_id"?: string,"last_value"?: number,"name"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "hub_counters_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"hub_invitations": {
                  Row: {
                    "accepted_at": string | null,"created_at": string,"email": string,"expires_at": string,"hub_id": string,"hub_role": string,"id": string,"invited_by": string | null,"token": string
                  }
                  Insert: {
                    "accepted_at"?: string | null,"created_at"?: string,"email": string,"expires_at"?: string,"hub_id": string,"hub_role"?: string,"id"?: string,"invited_by"?: string | null,"token"?: string
                  }
                  Update: {
                    "accepted_at"?: string | null,"created_at"?: string,"email"?: string,"expires_at"?: string,"hub_id"?: string,"hub_role"?: string,"id"?: string,"invited_by"?: string | null,"token"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "hub_invitations_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"hub_job_runs": {
                  Row: {
                    "error": string | null,"hub_id": string,"id": string,"job": string,"local_date": string,"ran_at": string,"result": string | null
                  }
                  Insert: {
                    "error"?: string | null,"hub_id": string,"id"?: string,"job": string,"local_date": string,"ran_at"?: string,"result"?: string | null
                  }
                  Update: {
                    "error"?: string | null,"hub_id"?: string,"id"?: string,"job"?: string,"local_date"?: string,"ran_at"?: string,"result"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "hub_job_runs_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"hub_memberships": {
                  Row: {
                    "created_at": string,"hub_id": string,"id": string,"role": string,"status": string,"user_id": string
                  }
                  Insert: {
                    "created_at"?: string,"hub_id": string,"id"?: string,"role": string,"status"?: string,"user_id": string
                  }
                  Update: {
                    "created_at"?: string,"hub_id"?: string,"id"?: string,"role"?: string,"status"?: string,"user_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "hub_memberships_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"hub_settings": {
                  Row: {
                    "bank_reconciliation_enabled": boolean,"branding": NonNullable<Json>,"certificate_template": NonNullable<Json>,"currency": string,"dropout_days": number,"email_from": string | null,"escalation_repeat_days": number | null,"escalation_steps": (number)[],"hub_id": string,"invoice_prefix": string,"locale": string,"payment_bank": Json | null,"paystack_public_key": string | null,"time_zone": string,"updated_at": string,"certificate_min_attendance_pct": number | null,"certificate_requires_all_assignments": boolean,"certificate_requires_capstone": boolean,"certificate_requires_competencies": boolean,"leaderboards_enabled": boolean,
                  }
                  Insert: {
                    "bank_reconciliation_enabled"?: boolean,"branding"?: NonNullable<Json>,"certificate_template"?: NonNullable<Json>,"currency": string,"dropout_days"?: number,"email_from"?: string | null,"escalation_repeat_days"?: number | null,"escalation_steps"?: (number)[],"hub_id": string,"invoice_prefix"?: string,"locale": string,"payment_bank"?: Json | null,"paystack_public_key"?: string | null,"time_zone": string,"updated_at"?: string,"certificate_min_attendance_pct"?: number | null,"certificate_requires_all_assignments"?: boolean,"certificate_requires_capstone"?: boolean,"certificate_requires_competencies"?: boolean,"leaderboards_enabled"?: boolean,
                  }
                  Update: {
                    "bank_reconciliation_enabled"?: boolean,"branding"?: NonNullable<Json>,"certificate_template"?: NonNullable<Json>,"currency"?: string,"dropout_days"?: number,"email_from"?: string | null,"escalation_repeat_days"?: number | null,"escalation_steps"?: (number)[],"hub_id"?: string,"invoice_prefix"?: string,"locale"?: string,"payment_bank"?: Json | null,"paystack_public_key"?: string | null,"time_zone"?: string,"updated_at"?: string,"certificate_min_attendance_pct"?: number | null,"certificate_requires_all_assignments"?: boolean,"certificate_requires_capstone"?: boolean,"certificate_requires_competencies"?: boolean,"leaderboards_enabled"?: boolean,
                  }
                  Relationships: [
                    {
      foreignKeyName: "hub_settings_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: true
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"hubs": {
                  Row: {
                    "created_at": string,"id": string,"name": string,"plan": string | null,"slug": string,"status": string
                  }
                  Insert: {
                    "created_at"?: string,"id"?: string,"name": string,"plan"?: string | null,"slug": string,"status"?: string
                  }
                  Update: {
                    "created_at"?: string,"id"?: string,"name"?: string,"plan"?: string | null,"slug"?: string,"status"?: string
                  }
                  Relationships: [
                    
                  ]
                },"installments": {
                  Row: {
                    "amount": number,"bank_transaction_id": string | null,"created_at": string,"due_date": string,"hub_id": string,"id": string,"invoice_id": string,"paid_at": string | null,"paid_at_actual": string | null,"paid_at_source": string,"paid_by": string | null,"status": string
                  }
                  Insert: {
                    "amount": number,"bank_transaction_id"?: string | null,"created_at"?: string,"due_date": string,"hub_id": string,"id"?: string,"invoice_id": string,"paid_at"?: string | null,"paid_at_actual"?: string | null,"paid_at_source"?: string,"paid_by"?: string | null,"status"?: string
                  }
                  Update: {
                    "amount"?: number,"bank_transaction_id"?: string | null,"created_at"?: string,"due_date"?: string,"hub_id"?: string,"id"?: string,"invoice_id"?: string,"paid_at"?: string | null,"paid_at_actual"?: string | null,"paid_at_source"?: string,"paid_by"?: string | null,"status"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "installments_bank_transaction_fkey"
      columns: ["hub_id","bank_transaction_id"]
isOneToOne: false
      referencedRelation: "bank_transactions"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "installments_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "installments_hub_id_invoice_id_fkey"
      columns: ["hub_id","invoice_id"]
isOneToOne: false
      referencedRelation: "invoices"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"invoice_change_requests": {
                  Row: {
                    "action": string,"created_at": string,"hub_id": string,"id": string,"invoice_id": string,"payload": Json | null,"reason": string | null,"requested_by": string | null,"reviewed_at": string | null,"reviewed_by": string | null,"status": string,"updated_at": string
                  }
                  Insert: {
                    "action": string,"created_at"?: string,"hub_id": string,"id"?: string,"invoice_id": string,"payload"?: Json | null,"reason"?: string | null,"requested_by"?: string | null,"reviewed_at"?: string | null,"reviewed_by"?: string | null,"status"?: string,"updated_at"?: string
                  }
                  Update: {
                    "action"?: string,"created_at"?: string,"hub_id"?: string,"id"?: string,"invoice_id"?: string,"payload"?: Json | null,"reason"?: string | null,"requested_by"?: string | null,"reviewed_at"?: string | null,"reviewed_by"?: string | null,"status"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "invoice_change_requests_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "invoice_change_requests_hub_id_invoice_id_fkey"
      columns: ["hub_id","invoice_id"]
isOneToOne: false
      referencedRelation: "invoices"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"invoices": {
                  Row: {
                    "created_at": string,"currency": string,"enrollment_id": string,"hub_id": string,"id": string,"invoice_number": string,"payment_plan_type": string,"status": string,"total_amount": number,"updated_at": string
                  }
                  Insert: {
                    "created_at"?: string,"currency": string,"enrollment_id": string,"hub_id": string,"id"?: string,"invoice_number": string,"payment_plan_type"?: string,"status"?: string,"total_amount": number,"updated_at"?: string
                  }
                  Update: {
                    "created_at"?: string,"currency"?: string,"enrollment_id"?: string,"hub_id"?: string,"id"?: string,"invoice_number"?: string,"payment_plan_type"?: string,"status"?: string,"total_amount"?: number,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "invoices_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "invoices_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "invoices_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"lead_activities": {
                  Row: {
                    "activity_type": string,"created_at": string,"created_by": string | null,"details": NonNullable<Json>,"hub_id": string,"id": string,"lead_id": string,"occurred_at": string,"title": string
                  }
                  Insert: {
                    "activity_type": string,"created_at"?: string,"created_by"?: string | null,"details"?: NonNullable<Json>,"hub_id": string,"id"?: string,"lead_id": string,"occurred_at"?: string,"title": string
                  }
                  Update: {
                    "activity_type"?: string,"created_at"?: string,"created_by"?: string | null,"details"?: NonNullable<Json>,"hub_id"?: string,"id"?: string,"lead_id"?: string,"occurred_at"?: string,"title"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "lead_activities_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "lead_activities_hub_id_lead_id_fkey"
      columns: ["hub_id","lead_id"]
isOneToOne: false
      referencedRelation: "crm_leads"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"lead_follow_ups": {
                  Row: {
                    "completed_at": string | null,"created_at": string,"due_at": string,"hub_id": string,"id": string,"lead_id": string,"notes": string | null,"owner_id": string,"reminder_sent_at": string | null,"status": string,"title": string,"updated_at": string
                  }
                  Insert: {
                    "completed_at"?: string | null,"created_at"?: string,"due_at": string,"hub_id": string,"id"?: string,"lead_id": string,"notes"?: string | null,"owner_id": string,"reminder_sent_at"?: string | null,"status"?: string,"title": string,"updated_at"?: string
                  }
                  Update: {
                    "completed_at"?: string | null,"created_at"?: string,"due_at"?: string,"hub_id"?: string,"id"?: string,"lead_id"?: string,"notes"?: string | null,"owner_id"?: string,"reminder_sent_at"?: string | null,"status"?: string,"title"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "lead_follow_ups_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "lead_follow_ups_hub_id_lead_id_fkey"
      columns: ["hub_id","lead_id"]
isOneToOne: false
      referencedRelation: "crm_leads"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"lead_score_events": {
                  Row: {
                    "created_at": string,"event_type": string,"external_key": string | null,"hub_id": string,"id": string,"lead_id": string,"points": number,"rule_id": string | null
                  }
                  Insert: {
                    "created_at"?: string,"event_type": string,"external_key"?: string | null,"hub_id": string,"id"?: string,"lead_id": string,"points": number,"rule_id"?: string | null
                  }
                  Update: {
                    "created_at"?: string,"event_type"?: string,"external_key"?: string | null,"hub_id"?: string,"id"?: string,"lead_id"?: string,"points"?: number,"rule_id"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "lead_score_events_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "lead_score_events_hub_id_lead_id_fkey"
      columns: ["hub_id","lead_id"]
isOneToOne: false
      referencedRelation: "crm_leads"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "lead_score_events_hub_id_rule_id_fkey"
      columns: ["hub_id","rule_id"]
isOneToOne: false
      referencedRelation: "lead_scoring_rules"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"lead_scoring_rules": {
                  Row: {
                    "active": boolean,"created_at": string,"event_type": string,"hub_id": string,"id": string,"label": string,"max_occurrences": number | null,"points": number,"updated_at": string
                  }
                  Insert: {
                    "active"?: boolean,"created_at"?: string,"event_type": string,"hub_id": string,"id"?: string,"label": string,"max_occurrences"?: number | null,"points": number,"updated_at"?: string
                  }
                  Update: {
                    "active"?: boolean,"created_at"?: string,"event_type"?: string,"hub_id"?: string,"id"?: string,"label"?: string,"max_occurrences"?: number | null,"points"?: number,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "lead_scoring_rules_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"lead_scoring_settings": {
                  Row: {
                    "hot_threshold": number,"hub_id": string,"id": string,"updated_at": string,"warm_threshold": number
                  }
                  Insert: {
                    "hot_threshold"?: number,"hub_id": string,"id"?: string,"updated_at"?: string,"warm_threshold"?: number
                  }
                  Update: {
                    "hot_threshold"?: number,"hub_id"?: string,"id"?: string,"updated_at"?: string,"warm_threshold"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "lead_scoring_settings_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: true
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"lead_sources": {
                  Row: {
                    "active": boolean,"created_at": string,"hub_id": string,"id": string,"name": string,"slug": string
                  }
                  Insert: {
                    "active"?: boolean,"created_at"?: string,"hub_id": string,"id"?: string,"name": string,"slug": string
                  }
                  Update: {
                    "active"?: boolean,"created_at"?: string,"hub_id"?: string,"id"?: string,"name"?: string,"slug"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "lead_sources_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"lead_tag_assignments": {
                  Row: {
                    "created_at": string,"hub_id": string,"id": string,"lead_id": string,"tag_id": string
                  }
                  Insert: {
                    "created_at"?: string,"hub_id": string,"id"?: string,"lead_id": string,"tag_id": string
                  }
                  Update: {
                    "created_at"?: string,"hub_id"?: string,"id"?: string,"lead_id"?: string,"tag_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "lead_tag_assignments_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "lead_tag_assignments_hub_id_lead_id_fkey"
      columns: ["hub_id","lead_id"]
isOneToOne: false
      referencedRelation: "crm_leads"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "lead_tag_assignments_hub_id_tag_id_fkey"
      columns: ["hub_id","tag_id"]
isOneToOne: false
      referencedRelation: "lead_tags"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"lead_tags": {
                  Row: {
                    "color": string,"created_at": string,"hub_id": string,"id": string,"name": string
                  }
                  Insert: {
                    "color"?: string,"created_at"?: string,"hub_id": string,"id"?: string,"name": string
                  }
                  Update: {
                    "color"?: string,"created_at"?: string,"hub_id"?: string,"id"?: string,"name"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "lead_tags_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"lessons": {
                  Row: {
                    "classroom_id": string,"content": string | null,"created_at": string,"created_by": string | null,"external_link": string | null,"hub_id": string,"id": string,"objectives": string | null,"order_index": number,"resources": Json | null,"title": string,"unit_id": string,"updated_at": string,"video_url": string | null
                  }
                  Insert: {
                    "classroom_id": string,"content"?: string | null,"created_at"?: string,"created_by"?: string | null,"external_link"?: string | null,"hub_id": string,"id"?: string,"objectives"?: string | null,"order_index"?: number,"resources"?: Json | null,"title": string,"unit_id": string,"updated_at"?: string,"video_url"?: string | null
                  }
                  Update: {
                    "classroom_id"?: string,"content"?: string | null,"created_at"?: string,"created_by"?: string | null,"external_link"?: string | null,"hub_id"?: string,"id"?: string,"objectives"?: string | null,"order_index"?: number,"resources"?: Json | null,"title"?: string,"unit_id"?: string,"updated_at"?: string,"video_url"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "lessons_hub_id_classroom_id_unit_id_fkey"
      columns: ["hub_id","classroom_id","unit_id"]
isOneToOne: false
      referencedRelation: "units"
      referencedColumns: ["hub_id","classroom_id","id"]
    },{
      foreignKeyName: "lessons_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "lessons_hub_id_unit_id_fkey"
      columns: ["hub_id","unit_id"]
isOneToOne: false
      referencedRelation: "units"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"marketing_campaign_enrollments": {
                  Row: {
                    "campaign_id": string,"created_at": string,"hub_id": string,"id": string,"lead_id": string,"next_send_at": string,"next_step_order": number,"status": string,"stop_reason": string | null,"updated_at": string
                  }
                  Insert: {
                    "campaign_id": string,"created_at"?: string,"hub_id": string,"id"?: string,"lead_id": string,"next_send_at"?: string,"next_step_order"?: number,"status"?: string,"stop_reason"?: string | null,"updated_at"?: string
                  }
                  Update: {
                    "campaign_id"?: string,"created_at"?: string,"hub_id"?: string,"id"?: string,"lead_id"?: string,"next_send_at"?: string,"next_step_order"?: number,"status"?: string,"stop_reason"?: string | null,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "marketing_campaign_enrollments_hub_id_campaign_id_fkey"
      columns: ["hub_id","campaign_id"]
isOneToOne: false
      referencedRelation: "marketing_campaigns"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "marketing_campaign_enrollments_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "marketing_campaign_enrollments_hub_id_lead_id_fkey"
      columns: ["hub_id","lead_id"]
isOneToOne: false
      referencedRelation: "crm_leads"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"marketing_campaign_steps": {
                  Row: {
                    "campaign_id": string,"created_at": string,"delay_hours": number,"hub_id": string,"id": string,"step_order": number,"template_id": string
                  }
                  Insert: {
                    "campaign_id": string,"created_at"?: string,"delay_hours"?: number,"hub_id": string,"id"?: string,"step_order": number,"template_id": string
                  }
                  Update: {
                    "campaign_id"?: string,"created_at"?: string,"delay_hours"?: number,"hub_id"?: string,"id"?: string,"step_order"?: number,"template_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "marketing_campaign_steps_hub_id_campaign_id_fkey"
      columns: ["hub_id","campaign_id"]
isOneToOne: false
      referencedRelation: "marketing_campaigns"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "marketing_campaign_steps_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "marketing_campaign_steps_hub_id_template_id_fkey"
      columns: ["hub_id","template_id"]
isOneToOne: false
      referencedRelation: "marketing_email_templates"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"marketing_campaigns": {
                  Row: {
                    "created_at": string,"entry_rules": NonNullable<Json>,"hub_id": string,"id": string,"name": string,"status": string,"updated_at": string
                  }
                  Insert: {
                    "created_at"?: string,"entry_rules"?: NonNullable<Json>,"hub_id": string,"id"?: string,"name": string,"status"?: string,"updated_at"?: string
                  }
                  Update: {
                    "created_at"?: string,"entry_rules"?: NonNullable<Json>,"hub_id"?: string,"id"?: string,"name"?: string,"status"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "marketing_campaigns_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"marketing_consent_history": {
                  Row: {
                    "consented": boolean,"created_at": string,"hub_id": string,"id": string,"ip_hash": string | null,"lead_id": string,"source": string
                  }
                  Insert: {
                    "consented": boolean,"created_at"?: string,"hub_id": string,"id"?: string,"ip_hash"?: string | null,"lead_id": string,"source": string
                  }
                  Update: {
                    "consented"?: boolean,"created_at"?: string,"hub_id"?: string,"id"?: string,"ip_hash"?: string | null,"lead_id"?: string,"source"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "marketing_consent_history_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "marketing_consent_history_hub_id_lead_id_fkey"
      columns: ["hub_id","lead_id"]
isOneToOne: false
      referencedRelation: "crm_leads"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"marketing_email_deliveries": {
                  Row: {
                    "bounced_at": string | null,"campaign_enrollment_id": string,"campaign_step_id": string,"clicked_at": string | null,"created_at": string,"delivered_at": string | null,"error_message": string | null,"hub_id": string,"id": string,"lead_id": string,"opened_at": string | null,"provider_message_id": string | null,"recipient_email": string | null,"rendered_html": string | null,"rendered_subject": string | null,"sent_at": string | null,"status": string
                  }
                  Insert: {
                    "bounced_at"?: string | null,"campaign_enrollment_id": string,"campaign_step_id": string,"clicked_at"?: string | null,"created_at"?: string,"delivered_at"?: string | null,"error_message"?: string | null,"hub_id": string,"id"?: string,"lead_id": string,"opened_at"?: string | null,"provider_message_id"?: string | null,"recipient_email"?: string | null,"rendered_html"?: string | null,"rendered_subject"?: string | null,"sent_at"?: string | null,"status"?: string
                  }
                  Update: {
                    "bounced_at"?: string | null,"campaign_enrollment_id"?: string,"campaign_step_id"?: string,"clicked_at"?: string | null,"created_at"?: string,"delivered_at"?: string | null,"error_message"?: string | null,"hub_id"?: string,"id"?: string,"lead_id"?: string,"opened_at"?: string | null,"provider_message_id"?: string | null,"recipient_email"?: string | null,"rendered_html"?: string | null,"rendered_subject"?: string | null,"sent_at"?: string | null,"status"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "marketing_email_deliveries_hub_id_campaign_enrollment_id_fkey"
      columns: ["hub_id","campaign_enrollment_id"]
isOneToOne: false
      referencedRelation: "marketing_campaign_enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "marketing_email_deliveries_hub_id_campaign_step_id_fkey"
      columns: ["hub_id","campaign_step_id"]
isOneToOne: false
      referencedRelation: "marketing_campaign_steps"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "marketing_email_deliveries_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "marketing_email_deliveries_hub_id_lead_id_fkey"
      columns: ["hub_id","lead_id"]
isOneToOne: false
      referencedRelation: "crm_leads"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"marketing_email_templates": {
                  Row: {
                    "active": boolean,"created_at": string,"html_body": string,"hub_id": string,"id": string,"name": string,"subject": string,"updated_at": string
                  }
                  Insert: {
                    "active"?: boolean,"created_at"?: string,"html_body": string,"hub_id": string,"id"?: string,"name": string,"subject": string,"updated_at"?: string
                  }
                  Update: {
                    "active"?: boolean,"created_at"?: string,"html_body"?: string,"hub_id"?: string,"id"?: string,"name"?: string,"subject"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "marketing_email_templates_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"modules": {
                  Row: {
                    "classroom_id": string,"created_at": string,"description": string | null,"hub_id": string,"id": string,"order_index": number,"title": string,"track_id": string,"updated_at": string
                  }
                  Insert: {
                    "classroom_id": string,"created_at"?: string,"description"?: string | null,"hub_id": string,"id"?: string,"order_index"?: number,"title": string,"track_id": string,"updated_at"?: string
                  }
                  Update: {
                    "classroom_id"?: string,"created_at"?: string,"description"?: string | null,"hub_id"?: string,"id"?: string,"order_index"?: number,"title"?: string,"track_id"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "modules_hub_id_classroom_id_track_id_fkey"
      columns: ["hub_id","classroom_id","track_id"]
isOneToOne: false
      referencedRelation: "tracks"
      referencedColumns: ["hub_id","classroom_id","id"]
    },{
      foreignKeyName: "modules_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "modules_hub_id_track_id_fkey"
      columns: ["hub_id","track_id"]
isOneToOne: false
      referencedRelation: "tracks"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"notifications": {
                  Row: {
                    "channel": string,"created_at": string,"enrollment_id": string | null,"entity_id": string | null,"hub_id": string,"id": string,"link": string | null,"message": string,"read": boolean,"sent_at": string | null,"title": string,"type": string,"user_id": string | null
                  }
                  Insert: {
                    "channel"?: string,"created_at"?: string,"enrollment_id"?: string | null,"entity_id"?: string | null,"hub_id": string,"id"?: string,"link"?: string | null,"message": string,"read"?: boolean,"sent_at"?: string | null,"title": string,"type": string,"user_id"?: string | null
                  }
                  Update: {
                    "channel"?: string,"created_at"?: string,"enrollment_id"?: string | null,"entity_id"?: string | null,"hub_id"?: string,"id"?: string,"link"?: string | null,"message"?: string,"read"?: boolean,"sent_at"?: string | null,"title"?: string,"type"?: string,"user_id"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "notifications_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "notifications_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "notifications_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"onboarding_deliveries": {
                  Row: {
                    "attempts": number,"bounced_at": string | null,"claimed_at": string | null,"clicked_at": string | null,"complained_at": string | null,"created_at": string,"delivered_at": string | null,"due_at": string,"error_message": string | null,"hub_id": string,"id": string,"journey_id": string,"opened_at": string | null,"provider_message_id": string | null,"sent_at": string | null,"status": string,"step_id": string | null,"subject": string | null
                  }
                  Insert: {
                    "attempts"?: number,"bounced_at"?: string | null,"claimed_at"?: string | null,"clicked_at"?: string | null,"complained_at"?: string | null,"created_at"?: string,"delivered_at"?: string | null,"due_at": string,"error_message"?: string | null,"hub_id": string,"id"?: string,"journey_id": string,"opened_at"?: string | null,"provider_message_id"?: string | null,"sent_at"?: string | null,"status"?: string,"step_id"?: string | null,"subject"?: string | null
                  }
                  Update: {
                    "attempts"?: number,"bounced_at"?: string | null,"claimed_at"?: string | null,"clicked_at"?: string | null,"complained_at"?: string | null,"created_at"?: string,"delivered_at"?: string | null,"due_at"?: string,"error_message"?: string | null,"hub_id"?: string,"id"?: string,"journey_id"?: string,"opened_at"?: string | null,"provider_message_id"?: string | null,"sent_at"?: string | null,"status"?: string,"step_id"?: string | null,"subject"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "onboarding_deliveries_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "onboarding_deliveries_hub_id_journey_id_fkey"
      columns: ["hub_id","journey_id"]
isOneToOne: false
      referencedRelation: "onboarding_journeys"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "onboarding_deliveries_hub_id_step_id_fkey"
      columns: ["hub_id","step_id"]
isOneToOne: false
      referencedRelation: "onboarding_steps"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"onboarding_journeys": {
                  Row: {
                    "enrollment_id": string,"full_name": string | null,"hub_id": string,"id": string,"normalized_email": string,"started_at": string,"status": string,"stop_reason": string | null
                  }
                  Insert: {
                    "enrollment_id": string,"full_name"?: string | null,"hub_id": string,"id"?: string,"normalized_email": string,"started_at"?: string,"status"?: string,"stop_reason"?: string | null
                  }
                  Update: {
                    "enrollment_id"?: string,"full_name"?: string | null,"hub_id"?: string,"id"?: string,"normalized_email"?: string,"started_at"?: string,"status"?: string,"stop_reason"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "onboarding_journeys_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "onboarding_journeys_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "onboarding_journeys_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"onboarding_settings": {
                  Row: {
                    "enabled": boolean,"hub_id": string,"id": string,"updated_at": string,"updated_by": string | null
                  }
                  Insert: {
                    "enabled"?: boolean,"hub_id": string,"id"?: string,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Update: {
                    "enabled"?: boolean,"hub_id"?: string,"id"?: string,"updated_at"?: string,"updated_by"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "onboarding_settings_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: true
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"onboarding_steps": {
                  Row: {
                    "active": boolean,"body": string,"created_at": string,"created_by": string | null,"delay_days": number,"from_name": string | null,"hub_id": string,"id": string,"reply_to": string | null,"subject": string,"updated_at": string
                  }
                  Insert: {
                    "active"?: boolean,"body"?: string,"created_at"?: string,"created_by"?: string | null,"delay_days"?: number,"from_name"?: string | null,"hub_id": string,"id"?: string,"reply_to"?: string | null,"subject": string,"updated_at"?: string
                  }
                  Update: {
                    "active"?: boolean,"body"?: string,"created_at"?: string,"created_by"?: string | null,"delay_days"?: number,"from_name"?: string | null,"hub_id"?: string,"id"?: string,"reply_to"?: string | null,"subject"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "onboarding_steps_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"organization_members": {
                  Row: {
                    "created_at": string,"hub_id": string,"id": string,"organization_id": string,"user_id": string
                  }
                  Insert: {
                    "created_at"?: string,"hub_id": string,"id"?: string,"organization_id": string,"user_id": string
                  }
                  Update: {
                    "created_at"?: string,"hub_id"?: string,"id"?: string,"organization_id"?: string,"user_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "organization_members_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "organization_members_hub_id_organization_id_fkey"
      columns: ["hub_id","organization_id"]
isOneToOne: false
      referencedRelation: "organizations"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"organizations": {
                  Row: {
                    "active": boolean,"contact_email": string | null,"contact_name": string | null,"created_at": string,"hub_id": string,"id": string,"organization_name": string,"organization_type": string,"updated_at": string
                  }
                  Insert: {
                    "active"?: boolean,"contact_email"?: string | null,"contact_name"?: string | null,"created_at"?: string,"hub_id": string,"id"?: string,"organization_name": string,"organization_type"?: string,"updated_at"?: string
                  }
                  Update: {
                    "active"?: boolean,"contact_email"?: string | null,"contact_name"?: string | null,"created_at"?: string,"hub_id"?: string,"id"?: string,"organization_name"?: string,"organization_type"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "organizations_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"other_income": {
                  Row: {
                    "amount": number,"category": string,"created_at": string,"hub_id": string,"id": string,"notes": string | null,"payer_name": string,"payment_date": string,"payment_method": string | null,"payment_reference": string | null,"recorded_by": string | null,"updated_at": string
                  }
                  Insert: {
                    "amount"?: number,"category": string,"created_at"?: string,"hub_id": string,"id"?: string,"notes"?: string | null,"payer_name": string,"payment_date"?: string,"payment_method"?: string | null,"payment_reference"?: string | null,"recorded_by"?: string | null,"updated_at"?: string
                  }
                  Update: {
                    "amount"?: number,"category"?: string,"created_at"?: string,"hub_id"?: string,"id"?: string,"notes"?: string | null,"payer_name"?: string,"payment_date"?: string,"payment_method"?: string | null,"payment_reference"?: string | null,"recorded_by"?: string | null,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "other_income_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"payment_escalations": {
                  Row: {
                    "enrollment_id": string,"hub_id": string,"id": string,"installment_id": string,"sent_at": string,"stage_day": number
                  }
                  Insert: {
                    "enrollment_id": string,"hub_id": string,"id"?: string,"installment_id": string,"sent_at"?: string,"stage_day": number
                  }
                  Update: {
                    "enrollment_id"?: string,"hub_id"?: string,"id"?: string,"installment_id"?: string,"sent_at"?: string,"stage_day"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "payment_escalations_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "payment_escalations_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "payment_escalations_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "payment_escalations_hub_id_installment_id_fkey"
      columns: ["hub_id","installment_id"]
isOneToOne: false
      referencedRelation: "installments"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"payment_followups": {
                  Row: {
                    "created_at": string,"created_by": string | null,"enrollment_id": string,"hub_id": string,"id": string,"kind": string,"note": string | null,"promised_amount": number | null,"promised_date": string | null
                  }
                  Insert: {
                    "created_at"?: string,"created_by"?: string | null,"enrollment_id": string,"hub_id": string,"id"?: string,"kind": string,"note"?: string | null,"promised_amount"?: number | null,"promised_date"?: string | null
                  }
                  Update: {
                    "created_at"?: string,"created_by"?: string | null,"enrollment_id"?: string,"hub_id"?: string,"id"?: string,"kind"?: string,"note"?: string | null,"promised_amount"?: number | null,"promised_date"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "payment_followups_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "payment_followups_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "payment_followups_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"payments": {
                  Row: {
                    "amount": number,"bank_transaction_id": string | null,"created_at": string,"hub_id": string,"id": string,"installment_id": string | null,"invoice_id": string,"notes": string | null,"paid_at_actual": string | null,"paid_at_source": string,"paid_by": string | null,"payment_date": string,"payment_method": string | null,"payment_reference": string
                  }
                  Insert: {
                    "amount": number,"bank_transaction_id"?: string | null,"created_at"?: string,"hub_id": string,"id"?: string,"installment_id"?: string | null,"invoice_id": string,"notes"?: string | null,"paid_at_actual"?: string | null,"paid_at_source"?: string,"paid_by"?: string | null,"payment_date"?: string,"payment_method"?: string | null,"payment_reference": string
                  }
                  Update: {
                    "amount"?: number,"bank_transaction_id"?: string | null,"created_at"?: string,"hub_id"?: string,"id"?: string,"installment_id"?: string | null,"invoice_id"?: string,"notes"?: string | null,"paid_at_actual"?: string | null,"paid_at_source"?: string,"paid_by"?: string | null,"payment_date"?: string,"payment_method"?: string | null,"payment_reference"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "payments_bank_transaction_fkey"
      columns: ["hub_id","bank_transaction_id"]
isOneToOne: false
      referencedRelation: "bank_transactions"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "payments_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "payments_hub_id_installment_id_fkey"
      columns: ["hub_id","installment_id"]
isOneToOne: false
      referencedRelation: "installments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "payments_hub_id_invoice_id_fkey"
      columns: ["hub_id","invoice_id"]
isOneToOne: false
      referencedRelation: "invoices"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"payroll_runs": {
                  Row: {
                    "amount": number,"created_at": string,"hub_id": string,"id": string,"notes": string | null,"paid_at": string | null,"pay_month": string,"staff_id": string,"status": string,"updated_at": string
                  }
                  Insert: {
                    "amount"?: number,"created_at"?: string,"hub_id": string,"id"?: string,"notes"?: string | null,"paid_at"?: string | null,"pay_month": string,"staff_id": string,"status"?: string,"updated_at"?: string
                  }
                  Update: {
                    "amount"?: number,"created_at"?: string,"hub_id"?: string,"id"?: string,"notes"?: string | null,"paid_at"?: string | null,"pay_month"?: string,"staff_id"?: string,"status"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "payroll_runs_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "payroll_runs_hub_id_staff_id_fkey"
      columns: ["hub_id","staff_id"]
isOneToOne: false
      referencedRelation: "staff"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"pending_admin_invites": {
                  Row: {
                    "accepted_at": string | null,"email": string,"hub_id": string,"id": string,"invited_at": string,"invited_by": string | null
                  }
                  Insert: {
                    "accepted_at"?: string | null,"email": string,"hub_id": string,"id"?: string,"invited_at"?: string,"invited_by"?: string | null
                  }
                  Update: {
                    "accepted_at"?: string | null,"email"?: string,"hub_id"?: string,"id"?: string,"invited_at"?: string,"invited_by"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "pending_admin_invites_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"pending_payments": {
                  Row: {
                    "amount": number,"created_at": string,"enrollment_id": string,"evidence_url": string,"hub_id": string,"id": string,"installment_id": string | null,"invoice_id": string,"notes": string | null,"payment_reference": string | null,"reviewed_at": string | null,"reviewed_by": string | null,"status": string,"submitted_by": string | null,"updated_at": string
                  }
                  Insert: {
                    "amount": number,"created_at"?: string,"enrollment_id": string,"evidence_url": string,"hub_id": string,"id"?: string,"installment_id"?: string | null,"invoice_id": string,"notes"?: string | null,"payment_reference"?: string | null,"reviewed_at"?: string | null,"reviewed_by"?: string | null,"status"?: string,"submitted_by"?: string | null,"updated_at"?: string
                  }
                  Update: {
                    "amount"?: number,"created_at"?: string,"enrollment_id"?: string,"evidence_url"?: string,"hub_id"?: string,"id"?: string,"installment_id"?: string | null,"invoice_id"?: string,"notes"?: string | null,"payment_reference"?: string | null,"reviewed_at"?: string | null,"reviewed_by"?: string | null,"status"?: string,"submitted_by"?: string | null,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "pending_payments_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "pending_payments_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "pending_payments_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "pending_payments_hub_id_installment_id_fkey"
      columns: ["hub_id","installment_id"]
isOneToOne: false
      referencedRelation: "installments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "pending_payments_hub_id_invoice_id_fkey"
      columns: ["hub_id","invoice_id"]
isOneToOne: false
      referencedRelation: "invoices"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"platform_admins": {
                  Row: {
                    "granted_at": string,"granted_by": string | null,"user_id": string
                  }
                  Insert: {
                    "granted_at"?: string,"granted_by"?: string | null,"user_id": string
                  }
                  Update: {
                    "granted_at"?: string,"granted_by"?: string | null,"user_id"?: string
                  }
                  Relationships: [
                    
                  ]
                },"presentation_grades": {
                  Row: {
                    "classroom_id": string,"created_at": string,"feedback": string | null,"graded_at": string | null,"graded_by": string | null,"hub_id": string,"id": string,"presentation_id": string,"score": number | null,"status": string,"student_id": string,"updated_at": string
                  }
                  Insert: {
                    "classroom_id": string,"created_at"?: string,"feedback"?: string | null,"graded_at"?: string | null,"graded_by"?: string | null,"hub_id": string,"id"?: string,"presentation_id": string,"score"?: number | null,"status"?: string,"student_id": string,"updated_at"?: string
                  }
                  Update: {
                    "classroom_id"?: string,"created_at"?: string,"feedback"?: string | null,"graded_at"?: string | null,"graded_by"?: string | null,"hub_id"?: string,"id"?: string,"presentation_id"?: string,"score"?: number | null,"status"?: string,"student_id"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "presentation_grades_hub_id_classroom_id_presentation_id_fkey"
      columns: ["hub_id","classroom_id","presentation_id"]
isOneToOne: false
      referencedRelation: "presentations"
      referencedColumns: ["hub_id","classroom_id","id"]
    },{
      foreignKeyName: "presentation_grades_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "presentation_grades_hub_id_presentation_id_fkey"
      columns: ["hub_id","presentation_id"]
isOneToOne: false
      referencedRelation: "presentations"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"presentations": {
                  Row: {
                    "classroom_id": string,"cohort_id": string,"created_at": string,"created_by": string | null,"hub_id": string,"id": string,"instructions": string | null,"max_score": number,"pass_score": number,"schedule_id": string,"status": string,"title": string,"updated_at": string
                  }
                  Insert: {
                    "classroom_id": string,"cohort_id": string,"created_at"?: string,"created_by"?: string | null,"hub_id": string,"id"?: string,"instructions"?: string | null,"max_score"?: number,"pass_score"?: number,"schedule_id": string,"status"?: string,"title": string,"updated_at"?: string
                  }
                  Update: {
                    "classroom_id"?: string,"cohort_id"?: string,"created_at"?: string,"created_by"?: string | null,"hub_id"?: string,"id"?: string,"instructions"?: string | null,"max_score"?: number,"pass_score"?: number,"schedule_id"?: string,"status"?: string,"title"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "presentations_hub_id_classroom_id_fkey"
      columns: ["hub_id","classroom_id"]
isOneToOne: false
      referencedRelation: "classrooms"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "presentations_hub_id_cohort_id_fkey"
      columns: ["hub_id","cohort_id"]
isOneToOne: false
      referencedRelation: "cohorts"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "presentations_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "presentations_hub_id_schedule_id_fkey"
      columns: ["hub_id","schedule_id"]
isOneToOne: true
      referencedRelation: "schedules"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"profiles": {
                  Row: {
                    "email": string | null,"full_name": string | null,"phone": string | null,"updated_at": string,"user_id": string
                  }
                  Insert: {
                    "email"?: string | null,"full_name"?: string | null,"phone"?: string | null,"updated_at"?: string,"user_id": string
                  }
                  Update: {
                    "email"?: string | null,"full_name"?: string | null,"phone"?: string | null,"updated_at"?: string,"user_id"?: string
                  }
                  Relationships: [
                    
                  ]
                },"competencies": {
                  Row: {
                    "archived_at": string | null,"created_at": string,"description": string | null,"hub_id": string,"id": string,"name": string,"position": number,"program_id": string,"track_level": string | null,"updated_at": string
                  }
                  Insert: {
                    "archived_at"?: string | null,"created_at"?: string,"description"?: string | null,"hub_id"?: string,"id"?: string,"name": string,"position"?: number,"program_id": string,"track_level"?: string | null,"updated_at"?: string
                  }
                  Update: {
                    "archived_at"?: string | null,"created_at"?: string,"description"?: string | null,"hub_id"?: string,"id"?: string,"name"?: string,"position"?: number,"program_id"?: string,"track_level"?: string | null,"updated_at"?: string
                  }
                  Relationships: []
                },"rubric_criteria": {
                  Row: {
                    "assignment_id": string,"competency_id": string | null,"created_at": string,"description": string | null,"hub_id": string,"id": string,"position": number,"title": string,"updated_at": string
                  }
                  Insert: {
                    "assignment_id": string,"competency_id"?: string | null,"created_at"?: string,"description"?: string | null,"hub_id"?: string,"id"?: string,"position"?: number,"title": string,"updated_at"?: string
                  }
                  Update: {
                    "assignment_id"?: string,"competency_id"?: string | null,"created_at"?: string,"description"?: string | null,"hub_id"?: string,"id"?: string,"position"?: number,"title"?: string,"updated_at"?: string
                  }
                  Relationships: []
                },"rubric_ratings": {
                  Row: {
                    "comment": string | null,"criterion_id": string,"hub_id": string,"id": string,"level": number,"rated_at": string,"rated_by": string | null,"submission_id": string
                  }
                  Insert: {
                    "comment"?: string | null,"criterion_id": string,"hub_id"?: string,"id"?: string,"level": number,"rated_at"?: string,"rated_by"?: string | null,"submission_id": string
                  }
                  Update: {
                    "comment"?: string | null,"criterion_id"?: string,"hub_id"?: string,"id"?: string,"level"?: number,"rated_at"?: string,"rated_by"?: string | null,"submission_id"?: string
                  }
                  Relationships: []
                },"data_support_awards": {
                  Row: {
                    "approved_at": string | null,"approved_by": string | null,"cohort_id": string | null,"created_at": string,"data_mb": number,"decline_reason": string | null,"declined_at": string | null,"declined_by": string | null,"hub_id": string,"id": string,"milestone_id": string,"network": string | null,"phone": string | null,"progress": Json,"reference": string | null,"sent_at": string | null,"sent_by": string | null,"status": string,"student_id": string | null,"student_name": string,"unit_cost": number | null
                  }
                  Insert: {
                    "approved_at"?: string | null,"approved_by"?: string | null,"cohort_id"?: string | null,"created_at"?: string,"data_mb": number,"decline_reason"?: string | null,"declined_at"?: string | null,"declined_by"?: string | null,"hub_id"?: string,"id"?: string,"milestone_id": string,"network"?: string | null,"phone"?: string | null,"progress"?: Json,"reference"?: string | null,"sent_at"?: string | null,"sent_by"?: string | null,"status": string,"student_id"?: string | null,"student_name": string,"unit_cost"?: number | null
                  }
                  Update: {
                    "approved_at"?: string | null,"approved_by"?: string | null,"cohort_id"?: string | null,"created_at"?: string,"data_mb"?: number,"decline_reason"?: string | null,"declined_at"?: string | null,"declined_by"?: string | null,"hub_id"?: string,"id"?: string,"milestone_id"?: string,"network"?: string | null,"phone"?: string | null,"progress"?: Json,"reference"?: string | null,"sent_at"?: string | null,"sent_by"?: string | null,"status"?: string,"student_id"?: string | null,"student_name"?: string,"unit_cost"?: number | null
                  }
                  Relationships: []
                },"data_support_lines": {
                  Row: {
                    "hub_id": string,"id": string,"network": string,"phone": string,"updated_at": string,"user_id": string
                  }
                  Insert: {
                    "hub_id"?: string,"id"?: string,"network": string,"phone": string,"updated_at"?: string,"user_id"?: string
                  }
                  Update: {
                    "hub_id"?: string,"id"?: string,"network"?: string,"phone"?: string,"updated_at"?: string,"user_id"?: string
                  }
                  Relationships: []
                },"data_support_milestones": {
                  Row: {
                    "assess_from": string | null,"created_at": string,"data_mb": number,"description": string | null,"hub_id": string,"id": string,"min_assignments_submitted": number | null,"min_attendance_pct": number | null,"min_classes_attended": number | null,"position": number,"requires_capstone": boolean,"session_id": string,"title": string,"unit_cost": number | null,"updated_at": string
                  }
                  Insert: {
                    "assess_from"?: string | null,"created_at"?: string,"data_mb": number,"description"?: string | null,"hub_id"?: string,"id"?: string,"min_assignments_submitted"?: number | null,"min_attendance_pct"?: number | null,"min_classes_attended"?: number | null,"position"?: number,"requires_capstone"?: boolean,"session_id": string,"title": string,"unit_cost"?: number | null,"updated_at"?: string
                  }
                  Update: {
                    "assess_from"?: string | null,"created_at"?: string,"data_mb"?: number,"description"?: string | null,"hub_id"?: string,"id"?: string,"min_assignments_submitted"?: number | null,"min_attendance_pct"?: number | null,"min_classes_attended"?: number | null,"position"?: number,"requires_capstone"?: boolean,"session_id"?: string,"title"?: string,"unit_cost"?: number | null,"updated_at"?: string
                  }
                  Relationships: []
                },"learner_intake": {
                  Row: {
                    "age_group": string | null,"answered_at": string | null,"class_times": string[],"created_at": string,"disability": string | null,"disability_consent_at": string | null,"disability_support": string | null,"evening_power": string | null,"gender": string | null,"hub_id": string,"id": string,"internet_access": string | null,"main_device": string | null,"other_barriers": string | null,"skipped_at": string | null,"state": string | null,"updated_at": string,"user_id": string,"weekly_data_spend": string | null
                  }
                  Insert: {
                    "age_group"?: string | null,"answered_at"?: string | null,"class_times"?: string[],"created_at"?: string,"disability"?: string | null,"disability_consent_at"?: string | null,"disability_support"?: string | null,"evening_power"?: string | null,"gender"?: string | null,"hub_id"?: string,"id"?: string,"internet_access"?: string | null,"main_device"?: string | null,"other_barriers"?: string | null,"skipped_at"?: string | null,"state"?: string | null,"updated_at"?: string,"user_id"?: string,"weekly_data_spend"?: string | null
                  }
                  Update: {
                    "age_group"?: string | null,"answered_at"?: string | null,"class_times"?: string[],"created_at"?: string,"disability"?: string | null,"disability_consent_at"?: string | null,"disability_support"?: string | null,"evening_power"?: string | null,"gender"?: string | null,"hub_id"?: string,"id"?: string,"internet_access"?: string | null,"main_device"?: string | null,"other_barriers"?: string | null,"skipped_at"?: string | null,"state"?: string | null,"updated_at"?: string,"user_id"?: string,"weekly_data_spend"?: string | null
                  }
                  Relationships: []
                },"leaderboard_preferences": {
                  Row: {
                    "hidden": boolean,"hub_id": string,"id": string,"updated_at": string,"user_id": string
                  }
                  Insert: {
                    "hidden"?: boolean,"hub_id"?: string,"id"?: string,"updated_at"?: string,"user_id"?: string
                  }
                  Update: {
                    "hidden"?: boolean,"hub_id"?: string,"id"?: string,"updated_at"?: string,"user_id"?: string
                  }
                  Relationships: []
                },"barrier_actions": {
                  Row: {
                    "body": string,"category": string | null,"created_at": string,"created_by": string | null,"hub_id": string,"id": string,"session_id": string | null,"title": string,"updated_at": string
                  }
                  Insert: {
                    "body": string,"category"?: string | null,"created_at"?: string,"created_by"?: string | null,"hub_id"?: string,"id"?: string,"session_id"?: string | null,"title": string,"updated_at"?: string
                  }
                  Update: {
                    "body"?: string,"category"?: string | null,"created_at"?: string,"created_by"?: string | null,"hub_id"?: string,"id"?: string,"session_id"?: string | null,"title"?: string,"updated_at"?: string
                  }
                  Relationships: []
                },"participation_barrier_updates": {
                  Row: {
                    "author_id": string | null,"barrier_id": string,"body": string | null,"created_at": string,"from_learner": boolean,"hub_id": string,"id": string,"shared_with_learner": boolean,"status_from": string | null,"status_to": string | null
                  }
                  Insert: {
                    "author_id"?: string | null,"barrier_id": string,"body"?: string | null,"created_at"?: string,"from_learner"?: boolean,"hub_id"?: string,"id"?: string,"shared_with_learner"?: boolean,"status_from"?: string | null,"status_to"?: string | null
                  }
                  Update: {
                    "author_id"?: string | null,"barrier_id"?: string,"body"?: string | null,"created_at"?: string,"from_learner"?: boolean,"hub_id"?: string,"id"?: string,"shared_with_learner"?: boolean,"status_from"?: string | null,"status_to"?: string | null
                  }
                  Relationships: []
                },"participation_barriers": {
                  Row: {
                    "category": string,"closed_at": string | null,"cohort_id": string | null,"created_at": string,"description": string,"first_response_at": string | null,"help_wanted": string | null,"hub_id": string,"id": string,"impact": string,"reference": string,"status": string,"student_id": string,"updated_at": string
                  }
                  Insert: {
                    "category": string,"closed_at"?: string | null,"cohort_id"?: string | null,"created_at"?: string,"description": string,"first_response_at"?: string | null,"help_wanted"?: string | null,"hub_id"?: string,"id"?: string,"impact": string,"reference": string,"status"?: string,"student_id": string,"updated_at"?: string
                  }
                  Update: {
                    "category"?: string,"closed_at"?: string | null,"cohort_id"?: string | null,"created_at"?: string,"description"?: string,"first_response_at"?: string | null,"help_wanted"?: string | null,"hub_id"?: string,"id"?: string,"impact"?: string,"reference"?: string,"status"?: string,"student_id"?: string,"updated_at"?: string
                  }
                  Relationships: []
                },"program_sessions": {
                  Row: {
                    "attrition_buffer_pct": number,"created_at": string,"end_date": string | null,"enrolment_target": number | null,"hub_id": string,"id": string,"name": string,"start_date": string | null,"updated_at": string
                  }
                  Insert: {
                    "attrition_buffer_pct"?: number,"created_at"?: string,"end_date"?: string | null,"enrolment_target"?: number | null,"hub_id"?: string,"id"?: string,"name": string,"start_date"?: string | null,"updated_at"?: string
                  }
                  Update: {
                    "attrition_buffer_pct"?: number,"created_at"?: string,"end_date"?: string | null,"enrolment_target"?: number | null,"hub_id"?: string,"id"?: string,"name"?: string,"start_date"?: string | null,"updated_at"?: string
                  }
                  Relationships: []
                },"programs": {
                  Row: {
                    "active": boolean,"created_at": string,"description": string | null,"hub_id": string,"id": string,"program_name": string,"updated_at": string
                  }
                  Insert: {
                    "active"?: boolean,"created_at"?: string,"description"?: string | null,"hub_id": string,"id"?: string,"program_name": string,"updated_at"?: string
                  }
                  Update: {
                    "active"?: boolean,"created_at"?: string,"description"?: string | null,"hub_id"?: string,"id"?: string,"program_name"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "programs_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"recurring_expenses": {
                  Row: {
                    "active": boolean,"amount": number,"category": string,"created_at": string,"created_by": string | null,"end_date": string | null,"frequency": string,"hub_id": string,"id": string,"last_posted_date": string | null,"next_due_date": string,"notes": string | null,"payment_method": string | null,"start_date": string,"updated_at": string,"vendor_name": string | null
                  }
                  Insert: {
                    "active"?: boolean,"amount"?: number,"category": string,"created_at"?: string,"created_by"?: string | null,"end_date"?: string | null,"frequency"?: string,"hub_id": string,"id"?: string,"last_posted_date"?: string | null,"next_due_date"?: string,"notes"?: string | null,"payment_method"?: string | null,"start_date"?: string,"updated_at"?: string,"vendor_name"?: string | null
                  }
                  Update: {
                    "active"?: boolean,"amount"?: number,"category"?: string,"created_at"?: string,"created_by"?: string | null,"end_date"?: string | null,"frequency"?: string,"hub_id"?: string,"id"?: string,"last_posted_date"?: string | null,"next_due_date"?: string,"notes"?: string | null,"payment_method"?: string | null,"start_date"?: string,"updated_at"?: string,"vendor_name"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "recurring_expenses_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"recurring_income": {
                  Row: {
                    "active": boolean,"amount": number,"category": string,"created_at": string,"created_by": string | null,"end_date": string | null,"frequency": string,"hub_id": string,"id": string,"last_posted_date": string | null,"next_due_date": string,"notes": string | null,"overdue_sent_at": string | null,"payer_email": string | null,"payer_name": string,"payer_phone": string | null,"payment_method": string | null,"reminder_1d_sent_at": string | null,"reminder_3d_sent_at": string | null,"start_date": string,"updated_at": string
                  }
                  Insert: {
                    "active"?: boolean,"amount"?: number,"category": string,"created_at"?: string,"created_by"?: string | null,"end_date"?: string | null,"frequency"?: string,"hub_id": string,"id"?: string,"last_posted_date"?: string | null,"next_due_date"?: string,"notes"?: string | null,"overdue_sent_at"?: string | null,"payer_email"?: string | null,"payer_name": string,"payer_phone"?: string | null,"payment_method"?: string | null,"reminder_1d_sent_at"?: string | null,"reminder_3d_sent_at"?: string | null,"start_date"?: string,"updated_at"?: string
                  }
                  Update: {
                    "active"?: boolean,"amount"?: number,"category"?: string,"created_at"?: string,"created_by"?: string | null,"end_date"?: string | null,"frequency"?: string,"hub_id"?: string,"id"?: string,"last_posted_date"?: string | null,"next_due_date"?: string,"notes"?: string | null,"overdue_sent_at"?: string | null,"payer_email"?: string | null,"payer_name"?: string,"payer_phone"?: string | null,"payment_method"?: string | null,"reminder_1d_sent_at"?: string | null,"reminder_3d_sent_at"?: string | null,"start_date"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "recurring_income_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"schedules": {
                  Row: {
                    "classroom_id": string,"cohort_id": string | null,"created_at": string,"created_by": string | null,"end_time": string,"hub_id": string,"id": string,"instructor_id": string | null,"lesson_id": string | null,"location": string | null,"meeting_link": string | null,"module_id": string | null,"recording_added_at": string | null,"recording_added_by": string | null,"recording_note": string | null,"recording_url": string | null,"scheduled_date": string,"start_time": string,"status": string,"title": string | null,"unit_id": string | null,"updated_at": string,"activity_session_label": string | null
                  }
                  Insert: {
                    "classroom_id": string,"cohort_id"?: string | null,"created_at"?: string,"created_by"?: string | null,"end_time": string,"hub_id": string,"id"?: string,"instructor_id"?: string | null,"lesson_id"?: string | null,"location"?: string | null,"meeting_link"?: string | null,"module_id"?: string | null,"recording_added_at"?: string | null,"recording_added_by"?: string | null,"recording_note"?: string | null,"recording_url"?: string | null,"scheduled_date": string,"start_time": string,"status"?: string,"title"?: string | null,"unit_id"?: string | null,"updated_at"?: string
                  }
                  Update: {
                    "classroom_id"?: string,"cohort_id"?: string | null,"created_at"?: string,"created_by"?: string | null,"end_time"?: string,"hub_id"?: string,"id"?: string,"instructor_id"?: string | null,"lesson_id"?: string | null,"location"?: string | null,"meeting_link"?: string | null,"module_id"?: string | null,"recording_added_at"?: string | null,"recording_added_by"?: string | null,"recording_note"?: string | null,"recording_url"?: string | null,"scheduled_date"?: string,"start_time"?: string,"status"?: string,"title"?: string | null,"unit_id"?: string | null,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "schedules_hub_id_classroom_id_fkey"
      columns: ["hub_id","classroom_id"]
isOneToOne: false
      referencedRelation: "classrooms"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "schedules_hub_id_cohort_id_fkey"
      columns: ["hub_id","cohort_id"]
isOneToOne: false
      referencedRelation: "cohorts"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "schedules_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "schedules_hub_id_instructor_id_fkey"
      columns: ["hub_id","instructor_id"]
isOneToOne: false
      referencedRelation: "staff"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "schedules_hub_id_lesson_id_fkey"
      columns: ["hub_id","lesson_id"]
isOneToOne: false
      referencedRelation: "lessons"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "schedules_hub_id_module_id_fkey"
      columns: ["hub_id","module_id"]
isOneToOne: false
      referencedRelation: "modules"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "schedules_hub_id_unit_id_fkey"
      columns: ["hub_id","unit_id"]
isOneToOne: false
      referencedRelation: "units"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"scholarships": {
                  Row: {
                    "amount": number,"applied_amount": number,"awarded_at": string,"awarded_by": string | null,"enrollment_id": string,"funded_by": string,"hub_id": string,"id": string,"reason": string,"revoke_reason": string | null,"revoked_at": string | null,"revoked_by": string | null
                  }
                  Insert: {
                    "amount": number,"applied_amount"?: number,"awarded_at"?: string,"awarded_by"?: string | null,"enrollment_id": string,"funded_by": string,"hub_id": string,"id"?: string,"reason": string,"revoke_reason"?: string | null,"revoked_at"?: string | null,"revoked_by"?: string | null
                  }
                  Update: {
                    "amount"?: number,"applied_amount"?: number,"awarded_at"?: string,"awarded_by"?: string | null,"enrollment_id"?: string,"funded_by"?: string,"hub_id"?: string,"id"?: string,"reason"?: string,"revoke_reason"?: string | null,"revoked_at"?: string | null,"revoked_by"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "scholarships_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "scholarships_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "scholarships_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"staff": {
                  Row: {
                    "account_number": string | null,"active": boolean,"bank_name": string | null,"base_salary": number,"created_at": string,"email": string | null,"externally_funded": boolean,"full_name": string,"funder_name": string | null,"hub_id": string,"id": string,"phone": string | null,"program_id": string | null,"role_title": string | null,"updated_at": string
                  }
                  Insert: {
                    "account_number"?: string | null,"active"?: boolean,"bank_name"?: string | null,"base_salary"?: number,"created_at"?: string,"email"?: string | null,"externally_funded"?: boolean,"full_name": string,"funder_name"?: string | null,"hub_id": string,"id"?: string,"phone"?: string | null,"program_id"?: string | null,"role_title"?: string | null,"updated_at"?: string
                  }
                  Update: {
                    "account_number"?: string | null,"active"?: boolean,"bank_name"?: string | null,"base_salary"?: number,"created_at"?: string,"email"?: string | null,"externally_funded"?: boolean,"full_name"?: string,"funder_name"?: string | null,"hub_id"?: string,"id"?: string,"phone"?: string | null,"program_id"?: string | null,"role_title"?: string | null,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "staff_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "staff_hub_id_program_id_fkey"
      columns: ["hub_id","program_id"]
isOneToOne: false
      referencedRelation: "programs"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"staff_invitations": {
                  Row: {
                    "accepted_at": string | null,"classroom_id": string,"created_at": string,"expires_at": string,"hub_id": string,"id": string,"invited_by": string | null,"staff_id": string,"staff_type": string,"status": string,"token": string
                  }
                  Insert: {
                    "accepted_at"?: string | null,"classroom_id": string,"created_at"?: string,"expires_at"?: string,"hub_id": string,"id"?: string,"invited_by"?: string | null,"staff_id": string,"staff_type": string,"status"?: string,"token"?: string
                  }
                  Update: {
                    "accepted_at"?: string | null,"classroom_id"?: string,"created_at"?: string,"expires_at"?: string,"hub_id"?: string,"id"?: string,"invited_by"?: string | null,"staff_id"?: string,"staff_type"?: string,"status"?: string,"token"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "staff_invitations_hub_id_classroom_id_fkey"
      columns: ["hub_id","classroom_id"]
isOneToOne: false
      referencedRelation: "classrooms"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "staff_invitations_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "staff_invitations_hub_id_staff_id_fkey"
      columns: ["hub_id","staff_id"]
isOneToOne: false
      referencedRelation: "staff"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"staff_invoices": {
                  Row: {
                    "amount": number,"created_at": string,"description": string | null,"evidence_url": string | null,"expense_id": string | null,"hub_id": string,"id": string,"rejection_reason": string | null,"reviewed_at": string | null,"reviewed_by": string | null,"staff_id": string | null,"staff_name": string,"status": string,"submitted_by": string | null,"title": string,"updated_at": string
                  }
                  Insert: {
                    "amount"?: number,"created_at"?: string,"description"?: string | null,"evidence_url"?: string | null,"expense_id"?: string | null,"hub_id": string,"id"?: string,"rejection_reason"?: string | null,"reviewed_at"?: string | null,"reviewed_by"?: string | null,"staff_id"?: string | null,"staff_name": string,"status"?: string,"submitted_by"?: string | null,"title": string,"updated_at"?: string
                  }
                  Update: {
                    "amount"?: number,"created_at"?: string,"description"?: string | null,"evidence_url"?: string | null,"expense_id"?: string | null,"hub_id"?: string,"id"?: string,"rejection_reason"?: string | null,"reviewed_at"?: string | null,"reviewed_by"?: string | null,"staff_id"?: string | null,"staff_name"?: string,"status"?: string,"submitted_by"?: string | null,"title"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "staff_invoices_hub_id_expense_id_fkey"
      columns: ["hub_id","expense_id"]
isOneToOne: false
      referencedRelation: "expenses"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "staff_invoices_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "staff_invoices_hub_id_staff_id_fkey"
      columns: ["hub_id","staff_id"]
isOneToOne: false
      referencedRelation: "staff"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                },"student_risk_flags": {
                  Row: {
                    "classroom_id": string | null,"cohort_id": string,"detail": NonNullable<Json>,"dismissed_at": string | null,"dismissed_by": string | null,"enrollment_id": string | null,"flagged_at": string,"hub_id": string,"id": string,"last_seen_at": string,"reason": string,"resolved_at": string | null,"student_id": string
                  }
                  Insert: {
                    "classroom_id"?: string | null,"cohort_id": string,"detail"?: NonNullable<Json>,"dismissed_at"?: string | null,"dismissed_by"?: string | null,"enrollment_id"?: string | null,"flagged_at"?: string,"hub_id": string,"id"?: string,"last_seen_at"?: string,"reason": string,"resolved_at"?: string | null,"student_id": string
                  }
                  Update: {
                    "classroom_id"?: string | null,"cohort_id"?: string,"detail"?: NonNullable<Json>,"dismissed_at"?: string | null,"dismissed_by"?: string | null,"enrollment_id"?: string | null,"flagged_at"?: string,"hub_id"?: string,"id"?: string,"last_seen_at"?: string,"reason"?: string,"resolved_at"?: string | null,"student_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "student_risk_flags_hub_id_classroom_id_fkey"
      columns: ["hub_id","classroom_id"]
isOneToOne: false
      referencedRelation: "classrooms"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "student_risk_flags_hub_id_cohort_id_fkey"
      columns: ["hub_id","cohort_id"]
isOneToOne: false
      referencedRelation: "cohorts"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "student_risk_flags_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "student_risk_flags_hub_id_enrollment_id_fkey"
      columns: ["hub_id","enrollment_id"]
isOneToOne: false
      referencedRelation: "enrollments_needing_duplicate_review"
      referencedColumns: ["hub_id","enrollment_id"]
    },{
      foreignKeyName: "student_risk_flags_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"tracks": {
                  Row: {
                    "classroom_id": string,"created_at": string,"curriculum_id": string,"description": string | null,"hub_id": string,"id": string,"order_index": number,"title": string,"updated_at": string
                  }
                  Insert: {
                    "classroom_id": string,"created_at"?: string,"curriculum_id": string,"description"?: string | null,"hub_id": string,"id"?: string,"order_index"?: number,"title": string,"updated_at"?: string
                  }
                  Update: {
                    "classroom_id"?: string,"created_at"?: string,"curriculum_id"?: string,"description"?: string | null,"hub_id"?: string,"id"?: string,"order_index"?: number,"title"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "tracks_hub_id_classroom_id_curriculum_id_fkey"
      columns: ["hub_id","classroom_id","curriculum_id"]
isOneToOne: false
      referencedRelation: "curricula"
      referencedColumns: ["hub_id","classroom_id","id"]
    },{
      foreignKeyName: "tracks_hub_id_curriculum_id_fkey"
      columns: ["hub_id","curriculum_id"]
isOneToOne: false
      referencedRelation: "curricula"
      referencedColumns: ["hub_id","id"]
    },{
      foreignKeyName: "tracks_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                },"units": {
                  Row: {
                    "classroom_id": string,"created_at": string,"description": string | null,"hub_id": string,"id": string,"module_id": string,"order_index": number,"title": string,"updated_at": string
                  }
                  Insert: {
                    "classroom_id": string,"created_at"?: string,"description"?: string | null,"hub_id": string,"id"?: string,"module_id": string,"order_index"?: number,"title": string,"updated_at"?: string
                  }
                  Update: {
                    "classroom_id"?: string,"created_at"?: string,"description"?: string | null,"hub_id"?: string,"id"?: string,"module_id"?: string,"order_index"?: number,"title"?: string,"updated_at"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "units_hub_id_classroom_id_module_id_fkey"
      columns: ["hub_id","classroom_id","module_id"]
isOneToOne: false
      referencedRelation: "modules"
      referencedColumns: ["hub_id","classroom_id","id"]
    },{
      foreignKeyName: "units_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "units_hub_id_module_id_fkey"
      columns: ["hub_id","module_id"]
isOneToOne: false
      referencedRelation: "modules"
      referencedColumns: ["hub_id","id"]
    }
                  ]
                }
          }
          Views: {
            "enrollments_needing_duplicate_review": {
                  Row: {
                    "amount_paid": number | null,"bank_confirmed": number | null,"created_at": string | null,"email": string | null,"enrollment_id": string | null,"full_name": string | null,"hub_id": string | null,"others_containing_this_name": number | null,"others_on_this_number": number | null,"paid_installments": number | null,"phone_normalized": string | null,"program_name": string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "enrollments_hub_id_fkey"
      columns: ["hub_id"]
isOneToOne: false
      referencedRelation: "hubs"
      referencedColumns: ["id"]
    }
                  ]
                }
          }
          Functions: {
            "_bump_hub_counter":
{ Args: { "p_hub_id": string,"p_name": string }; Returns: number
                           },
"_can_manage_cohort_students":
{ Args: { "p_cohort_id": string }; Returns: boolean
                           },
"_can_manage_dropout":
{ Args: { "p_case": Database["public"]['Tables']["dropout_cases"]['Row'] }; Returns: boolean
                           },
"_cohort_analytics":
{ Args: { "p_cohort_id": string }; Returns: Json
                           },
"_cohort_setup_gaps":
{ Args: Record<PropertyKey, never>; Returns: {
              "classroom_id": string,"classroom_name": string,"cohort_id": string,"cohort_label": string,"end_date": string,"ended": boolean,"hub_id": string,"needs_schedule": boolean,"needs_tutor": boolean,"past_sessions": number,"primary_tutor_id": string,"primary_tutor_name": string,"program_id": string,"start_date": string,"status": string
            }[]
                           },
"_collections_on_hold":
{ Args: { "p_enrollment_id": string }; Returns: boolean
                           },
"_countable_attendance_sessions":
{ Args: { "p_hub_id"?: string }; Returns: {
              "cohort_id": string,"cohort_size": number,"countable": boolean,"created_at": string,"marked": number,"session_id": string
            }[]
                           },
"_current_risk_signals":
{ Args: { "p_hub_id"?: string }; Returns: {
              "classroom_id": string,"cohort_id": string,"detail": Json,"enrollment_id": string,"hub_id": string,"reason": string,"student_id": string
            }[]
                           },
"_deny":
{ Args: { "p_ok": boolean }; Returns: undefined
                           },
"_digest_audience":
{ Args: { "p_hub_id": string }; Returns: {
              "full_name": string,"normalized_email": string,"recipient_kind": string
            }[]
                           },
"_dropout_staff":
{ Args: { "p_case": Database["public"]['Tables']["dropout_cases"]['Row'] }; Returns: (string)[]
                           },
"_enrollment_cohort":
{ Args: { "p_enrollment_id": string }; Returns: string
                           },
"_enrollment_hub":
{ Args: { "p_enrollment_id": string }; Returns: string
                           },
"_enrollment_outstanding":
{ Args: { "p_enrollment_id": string }; Returns: number
                           },
"_format_invoice_number":
{ Args: { "p_hub_id": string }; Returns: string
                           },
"_hub_display_name":
{ Args: { "p_hub": string }; Returns: string
                           },
"_hub_today":
{ Args: { "p_hub": string }; Returns: string
                           },
"_issue_certificate":
{ Args: { "p_enrollment_id": string,"p_fee_override": string,"p_request_id": string,"p_student_name": string }; Returns: string
                           },
"_ladder_stage":
{ Args: { "p_days_overdue": number,"p_repeat": number,"p_steps": (number)[] }; Returns: number
                           },
"_money_text":
{ Args: { "p_amount": number,"p_hub": string }; Returns: string
                           },
"_next_cohort_for":
{ Args: { "p_after_cohort": string,"p_enrollment_id": string }; Returns: string
                           },
"_oldest_overdue":
{ Args: { "p_hub_id"?: string }; Returns: {
              "amount": number,"days_overdue": number,"due_date": string,"enrollment_id": string,"hub_id": string,"installment_id": string,"invoice_id": string
            }[]
                           },
"_pause_date":
{ Args: { "p_due_date": string,"p_installment_id": string }; Returns: string
                           },
"_payment_followup_state":
{ Args: { "p_hub_id": string }; Returns: {
              "contacts": number,"enrollment_id": string,"last_at": string,"last_by": string,"last_kind": string,"last_note": string,"promise_active": boolean,"promise_broken": boolean,"promised_amount": number,"promised_date": string,"written_off": boolean
            }[]
                           },
"_recompute_enrollment_totals":
{ Args: { "p_enrollment_id": string }; Returns: undefined
                           },
"accept_hub_invitation":
{ Args: { "p_token": string,"p_user_id": string }; Returns: undefined
                           },
"accept_staff_invitation":
{ Args: { "p_token": string,"p_user_id": string }; Returns: Json
                           },
"activate_marketing_campaign":
{ Args: { "p_campaign_id": string }; Returns: undefined
                           },
"activity_scope_label":
{ Args: { "p_classroom_id": string,"p_cohort_id": string }; Returns: string
                           },
"activity_session_label":
{ Args: { "p_schedule": Database["public"]['Tables']["schedules"]['Row'] }; Returns: string
                           },
"activity_staff_audience":
{ Args: { "p_classroom_id": string }; Returns: (string)[]
                           },
"activity_student_audience":
{ Args: { "p_classroom_id": string,"p_cohort_id": string }; Returns: (string)[]
                           },
"add_student_to_cohort":
{ Args: { "p_cohort_id": string,"p_enrollment_id"?: string,"p_student_id": string }; Returns: undefined
                           },
"admin_delete_enrollment":
{ Args: { "p_enrollment_id": string }; Returns: undefined
                           },
"admin_delete_invoice":
{ Args: { "p_invoice_id": string }; Returns: undefined
                           },
"admin_update_invoice":
{ Args: { "p_installments"?: Json,"p_invoice_id": string,"p_total_amount": number }; Returns: undefined
                           },
"approve_invoice_change":
{ Args: { "p_request_id": string }; Returns: undefined
                           },
"approve_staff_invoice":
{ Args: { "p_id": string,"p_payment_date"?: string }; Returns: string
                           },
"assign_staff_to_classroom":
{ Args: { "p_classroom_id": string,"p_staff_id": string,"p_staff_type": string }; Returns: string
                           },
"auto_enroll_student_classroom":
{ Args: { "p_enrollment_id": string }; Returns: undefined
                           },
"award_scholarship":
{ Args: { "p_amount": number,"p_enrollment_id": string,"p_funded_by"?: string,"p_reason": string }; Returns: string
                           },
"bank_reconciliation_enabled":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           },
"calendar_feed_events":
{ Args: { "p_token": string }; Returns: {
              "all_day": boolean,"description": string,"ends_at": string,"kind": string,"location": string,"starts_at": string,"status": string,"title": string,"uid": string,"updated_at": string,"url": string
            }[]
                           },
"call_edge_function":
{ Args: { "p_name": string }; Returns: number
                           },
"can_approve_certificate":
{ Args: { "p_enrollment_id": string }; Returns: boolean
                           },
"can_award_scholarship":
{ Args: { "p_enrollment_id": string }; Returns: boolean
                           },
"can_issue_certificate":
{ Args: { "p_enrollment_id": string }; Returns: boolean
                           },
"can_manage_crm":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           },
"can_request_certificate":
{ Args: { "p_enrollment_id": string }; Returns: boolean
                           },
"can_set_schedule":
{ Args: { "_classroom_id": string,"_cohort_id"?: string }; Returns: boolean
                           },
"can_view_activity_report":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           },
"cancel_admin_invite":
{ Args: { "p_email": string }; Returns: undefined
                           },
"cancel_certificate_request":
{ Args: { "p_request_id": string }; Returns: undefined
                           },
"choose_dropout_option":
{ Args: { "p_choice": string,"p_note"?: string,"p_token": string }; Returns: string
                           },
"claim_digest_deliveries":
{ Args: { "p_hub_id"?: string,"p_limit"?: number }; Returns: {
              "body": string,"delivery_id": string,"digest_id": string,"full_name": string,"hub_id": string,"hub_name": string,"normalized_email": string,"subject": string
            }[]
                           },
"claim_dropout_outreach":
{ Args: { "p_hub_id"?: string }; Returns: {
              "case_id": string,"cohort_label": string,"email": string,"full_name": string,"hub_name": string,"message_no": number,"next_cohort_label": string,"next_cohort_start": string,"phone": string,"program_name": string,"reply_to": string,"token": string,"whatsapp_ok": boolean
            }[]
                           },
"claim_onboarding_emails":
{ Args: { "p_hub_id"?: string,"p_limit"?: number }; Returns: {
              "body": string,"cohort_label": string,"cohort_start": string,"delivery_id": string,"from_name": string,"full_name": string,"hub_id": string,"hub_name": string,"normalized_email": string,"program_name": string,"reply_to": string,"subject": string
            }[]
                           },
"classroom_admin_access":
{ Args: { "_classroom_id": string }; Returns: boolean
                           },
"classroom_attendance_access":
{ Args: { "_classroom_id": string }; Returns: boolean
                           },
"classroom_manage_access":
{ Args: { "_classroom_id": string }; Returns: boolean
                           },
"classroom_read_access":
{ Args: { "_classroom_id": string }; Returns: boolean
                           },
"classroom_staff_access":
{ Args: { "_classroom_id": string }; Returns: boolean
                           },
"clone_curriculum_v2":
{ Args: { "p_source_curriculum_id": string,"p_target_classroom_id": string,"p_title"?: string }; Returns: string
                           },
"cohort_is_mine":
{ Args: { "_cohort_id": string }; Returns: boolean
                           },
"complete_lead_follow_up":
{ Args: { "p_follow_up_id": string,"p_next_due_at"?: string,"p_outcome"?: string }; Returns: undefined
                           },
"compute_cohort_graduation":
{ Args: { "p_cohort_id": string }; Returns: undefined
                           },
"compute_next_recurrence":
{ Args: { "_d": string,"_freq": string }; Returns: string
                           },
"confirm_bank_match":
{ Args: { "p_bank_transaction_id": string,"p_installment_id": string }; Returns: undefined
                           },
"convert_crm_lead":
{ Args: { "p_lead_id": string,"p_program_id": string,"p_total_amount"?: number }; Returns: string
                           },
"create_admin_invite":
{ Args: { "p_email": string }; Returns: undefined
                           },
"create_curriculum_from_structure":
{ Args: { "p_classroom_id": string,"p_structure": Json }; Returns: string
                           },
"current_hub_id":
{ Args: Record<PropertyKey, never>; Returns: string
                           },
"curriculum_add_lesson":
{ Args: { "p_content"?: string,"p_objectives"?: string,"p_title": string,"p_unit_id": string }; Returns: string
                           } |
{ Args: { "p_content"?: string,"p_external_link"?: string,"p_objectives"?: string,"p_title": string,"p_unit_id": string,"p_video_url"?: string }; Returns: string
                           },
"curriculum_add_module":
{ Args: { "p_description"?: string,"p_title": string,"p_track_id": string }; Returns: string
                           },
"curriculum_add_track":
{ Args: { "p_curriculum_id": string,"p_description"?: string,"p_title": string }; Returns: string
                           },
"curriculum_add_unit":
{ Args: { "p_description"?: string,"p_module_id": string,"p_title": string }; Returns: string
                           },
"curriculum_delete_lesson":
{ Args: { "p_id": string }; Returns: undefined
                           },
"curriculum_delete_module":
{ Args: { "p_id": string }; Returns: undefined
                           },
"curriculum_delete_track":
{ Args: { "p_id": string }; Returns: undefined
                           },
"curriculum_delete_unit":
{ Args: { "p_id": string }; Returns: undefined
                           },
"curriculum_update_lesson":
{ Args: { "p_content"?: string,"p_id": string,"p_objectives"?: string,"p_order_index"?: number,"p_title"?: string }; Returns: undefined
                           } |
{ Args: { "p_content"?: string,"p_external_link"?: string,"p_id": string,"p_objectives"?: string,"p_order_index"?: number,"p_title"?: string,"p_video_url"?: string }; Returns: undefined
                           },
"curriculum_update_module":
{ Args: { "p_description"?: string,"p_id": string,"p_order_index"?: number,"p_title"?: string }; Returns: undefined
                           },
"curriculum_update_track":
{ Args: { "p_description"?: string,"p_id": string,"p_order_index"?: number,"p_title"?: string }; Returns: undefined
                           },
"curriculum_update_unit":
{ Args: { "p_description"?: string,"p_id": string,"p_order_index"?: number,"p_title"?: string }; Returns: undefined
                           },
"decide_certificate_request":
{ Args: { "p_approve": boolean,"p_fee_override"?: string,"p_note"?: string,"p_request_id": string,"p_student_name"?: string }; Returns: string
                           },
"detect_dropouts":
{ Args: { "p_hub_id"?: string }; Returns: number
                           },
"dismiss_student_risk_flag":
{ Args: { "p_flag_id": string }; Returns: undefined
                           },
"escalation_stage":
{ Args: { "p_days_overdue": number,"p_hub_id": string }; Returns: number
                           },
"evaluate_lead_campaigns":
{ Args: { "p_lead_id": string }; Returns: undefined
                           },
"finish_digests":
{ Args: { "p_hub_id"?: string }; Returns: number
                           },
"generate_attendance_session":
{ Args: { "p_classroom_id": string,"p_cohort_id"?: string,"p_duration_mins"?: number,"p_late_after_mins"?: number,"p_lesson_id"?: string,"p_schedule_id"?: string }; Returns: {
              "classroom_id": string,
"closed_at": string | null,
"code": string,
"code_expires_at": string,
"cohort_id": string | null,
"created_at": string,
"duration_mins": number,
"generated_by": string | null,
"hub_id": string,
"id": string,
"late_after_mins": number,
"lesson_id": string | null,
"schedule_id": string | null,
"status": string
            }
                          SetofOptions: {
        from: "*"
        to: "attendance_sessions"
        isOneToOne: true
        isSetofReturn: false
      } },
"generate_class_schedule":
{ Args: { "p_classroom_id": string,"p_cohort_id"?: string,"p_days_of_week": (number)[],"p_end_date": string,"p_end_time": string,"p_module_id": string,"p_start_date": string,"p_start_time": string }; Returns: {
              "end_time": string,"id": string,"scheduled_date": string,"start_time": string,"title": string
            }[]
                           },
"generate_cohort_schedule":
{ Args: { "p_cohort_id": string,"p_days": (string)[],"p_end_time": string,"p_instructor_id"?: string,"p_start_time": string }; Returns: number
                           },
"get_activity_classroom_stats":
{ Args: { "p_since": string,"p_until"?: string }; Returns: {
              "check_ins": number,"classes_cancelled": number,"classes_held": number,"classroom_id": string,"classroom_name": string,"hub_name": string,"last_activity_at": string,"submissions": number
            }[]
                           },
"get_activity_counts":
{ Args: { "p_since"?: string,"p_until"?: string }; Returns: {
              "category": string,"event_type": string,"total": number
            }[]
                           },
"get_activity_report":
{ Args: { "p_category"?: string,"p_limit"?: number,"p_since"?: string,"p_until"?: string }; Returns: {
              "actor_id": string,"actor_name": string,"category": string,"classroom_id": string,"classroom_name": string,"cohort_id": string,"cohort_label": string,"created_at": string,"details": Json,"entity_id": string,"entity_type": string,"event_type": string,"hub_id": string,"hub_name": string,"id": string,"summary": string
            }[]
                           },
"get_activity_stats":
{ Args: { "p_since": string,"p_until"?: string }; Returns: Json
                           },
"get_calendar_feed_token":
{ Args: { "p_rotate"?: boolean }; Returns: string
                           },
"get_certificates_for":
{ Args: { "p_enrollment_ids": (string)[] }; Returns: {
              "can_approve": boolean,"can_request": boolean,"certificate_id": string,"code": string,"emailed_at": string,"enrollment_id": string,"is_ceo": boolean,"issued_at": string,"issued_by_name": string,"outstanding": number,"request_id": string,"requested_at": string,"requested_by_name": string
            }[]
                           },
"get_classroom_curricula":
{ Args: { "p_classroom_id": string }; Returns: Json
                           },
"get_classroom_curricula_trees":
{ Args: { "p_classroom_id": string }; Returns: Json
                           },
"get_classroom_lesson_options":
{ Args: { "p_classroom_id": string }; Returns: {
              "curriculum_id": string,"curriculum_title": string,"lesson_id": string,"lesson_title": string,"module_id": string,"module_title": string,"track_id": string,"track_title": string,"unit_id": string,"unit_title": string
            }[]
                           },
"get_classroom_schedules":
{ Args: { "p_classroom_id": string }; Returns: Json
                           },
"get_classroom_scope_options":
{ Args: { "p_classroom_id": string }; Returns: Json
                           },
"get_classroom_students":
{ Args: { "p_classroom_id": string }; Returns: {
              "cohort_id": string,"cohort_label": string,"email": string,"enrollment_status": string,"full_name": string,"id": string,"user_id": string
            }[]
                           },
"get_cohort_analytics":
{ Args: { "p_cohort_id": string }; Returns: Json
                           },
"get_cohort_members":
{ Args: { "p_cohort_id": string }; Returns: {
              "cohort_id": string,"email": string,"enrollment_id": string,"full_name": string,"id": string,"joined_at": string,"status": string,"student_id": string
            }[]
                           },
"get_collection_details":
{ Args: Record<PropertyKey, never>; Returns: Json[]
                           },
"get_crm_report":
{ Args: { "p_from": string,"p_to": string }; Returns: Json
                           },
"get_curriculum_tree":
{ Args: { "p_curriculum_id": string }; Returns: Json
                           },
"get_dashboard_stats":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_dropout_choice":
{ Args: { "p_token": string }; Returns: Json
                           },
"get_email_engagement":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_enrollment_field_values":
{ Args: { "p_enrollment_id": string }; Returns: {
              "field_key": string,"value": string
            }[]
                           },
"get_enrollment_for_completion":
{ Args: { "p_enrollment_id": string }; Returns: {
              "email": string,"full_name": string,"hub_id": string,"id": string,"phone": string,"profile_requirements_version": number,"program_name": string,"user_id": string
            }[]
                           },
"get_enrollment_performance":
{ Args: { "p_end_date"?: string,"p_months"?: number,"p_start_date"?: string }; Returns: {
              "achievement_pct": number,"actual_count": number,"month": string,"target_count": number,"variance": number
            }[]
                           },
"get_finance_summary":
{ Args: { "p_end_date"?: string,"p_months"?: number,"p_start_date"?: string }; Returns: {
              "expenses_total": number,"month": string,"other_income_total": number,"payroll_total": number,"profit": number,"revenue": number,"revenue_cash": number
            }[]
                           },
"get_hub_invitation":
{ Args: { "p_token": string }; Returns: {
              "accepted": boolean,"email": string,"expires_at": string,"hub_id": string,"hub_name": string,"hub_role": string,"hub_slug": string
            }[]
                           },
"get_hub_secret":
{ Args: { "p_hub_id": string,"p_name": string }; Returns: string
                           },
"get_hub_settings":
{ Args: Record<PropertyKey, never>; Returns: {
              "bank_reconciliation_enabled": boolean,
"branding": NonNullable<Json>,
"certificate_template": NonNullable<Json>,
"currency": string,
"dropout_days": number,
"email_from": string | null,
"escalation_repeat_days": number | null,
"escalation_steps": (number)[],
"hub_id": string,
"invoice_prefix": string,
"locale": string,
"payment_bank": Json | null,
"paystack_public_key": string | null,
"time_zone": string,
"updated_at": string
            }
                          SetofOptions: {
        from: "*"
        to: "hub_settings"
        isOneToOne: true
        isSetofReturn: false
      } },
"get_my_hubs":
{ Args: Record<PropertyKey, never>; Returns: {
              "hub_id": string,"name": string,"roles": (string)[],"slug": string,"status": string
            }[]
                           },
"get_onboarding_overview":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"get_payment_followup_state":
{ Args: Record<PropertyKey, never>; Returns: Json[]
                           },
"get_public_cohorts":
{ Args: { "p_slug": string }; Returns: {
              "cohort_label": string,"end_date": string,"id": string,"program_id": string,"start_date": string,"status": string
            }[]
                           },
"get_public_custom_fields":
{ Args: { "p_slug": string }; Returns: {
              "active": boolean,
"created_at": string,
"field_type": string,
"hub_id": string,
"id": string,
"key": string,
"label": string,
"options": Json | null,
"required": boolean,
"sort_order": number,
"visible_to_organization": boolean,
"visible_to_student": boolean
            }[]
                          SetofOptions: {
        from: "*"
        to: "custom_fields"
        isOneToOne: false
        isSetofReturn: true
      } },
"get_public_hub":
{ Args: { "p_slug": string }; Returns: {
              "branding": Json,"currency": string,"hub_id": string,"locale": string,"name": string,"payment_bank": Json,"paystack_public_key": string,"slug": string,"time_zone": string
            }[]
                           },
"get_public_programs":
{ Args: { "p_slug": string }; Returns: {
              "description": string,"id": string,"program_name": string
            }[]
                           },
"get_schedule_permissions":
{ Args: { "p_classroom_id": string }; Returns: {
              "allowed": boolean,"cohort_id": string
            }[]
                           },
"get_staff_invitation":
{ Args: { "p_token": string }; Returns: {
              "classroom_name": string,"expires_at": string,"hub_id": string,"hub_name": string,"hub_slug": string,"staff_name": string,"staff_type": string,"status": string
            }[]
                           },
"get_staff_names":
{ Args: { "p_ids": (string)[] }; Returns: {
              "full_name": string,"id": string
            }[]
                           },
"get_student_progress":
{ Args: { "p_cohort_id": string,"p_student_id": string }; Returns: Json
                           },
"get_student_risk_flags":
{ Args: { "p_classroom_id": string }; Returns: Json
                           },
"get_unit_lessons":
{ Args: { "p_unit_id": string }; Returns: {
              "content": string,"external_link": string,"id": string,"objectives": string,"order_index": number,"resources": Json,"title": string,"unit_id": string,"video_url": string
            }[]
                           },
"grant_activity_report_access":
{ Args: { "p_user_id": string }; Returns: string
                           },
"has_any_hub_role":
{ Args: { "p_roles": (string)[] }; Returns: boolean
                           },
"has_hub_role":
{ Args: { "p_role": string }; Returns: boolean
                           },
"hub_secret_names":
{ Args: { "p_hub_id": string }; Returns: (string)[]
                           },
"i_can_edit_hub_cohorts":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           },
"import_email_contacts":
{ Args: { "p_contacts": Json,"p_list_name": string }; Returns: Json
                           },
"invite_admin":
{ Args: { "p_email": string }; Returns: undefined
                           },
"is_open_hub_folder":
{ Args: { "p_folder": string }; Returns: boolean
                           },
"is_platform_admin":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           },
"issue_certificate":
{ Args: { "p_enrollment_id": string,"p_fee_override"?: string,"p_student_name"?: string }; Returns: string
                           },
"link_enrollment_to_user":
{ Args: { "p_enrollment_id": string }; Returns: undefined
                           },
"list_activity_report_candidates":
{ Args: Record<PropertyKey, never>; Returns: {
              "email": string,"full_name": string,"hub_id": string,"hub_name": string,"user_id": string
            }[]
                           },
"list_activity_report_viewers":
{ Args: Record<PropertyKey, never>; Returns: {
              "email": string,"full_name": string,"granted_at": string,"granted_by_name": string,"hub_id": string,"hub_name": string,"id": string,"user_id": string
            }[]
                           },
"list_admins":
{ Args: Record<PropertyKey, never>; Returns: {
              "email": string,"is_super": boolean,"pending": boolean,"user_id": string
            }[]
                           },
"list_audit_logs":
{ Args: { "p_limit"?: number }; Returns: {
              "action": string,"created_at": string,"details": Json,"entity_id": string,"entity_type": string,"id": string,"user_email": string,"user_id": string
            }[]
                           },
"list_certificate_requests":
{ Args: { "p_status"?: string }; Returns: Json
                           },
"list_cohort_setup_gaps":
{ Args: { "p_classroom_id"?: string }; Returns: {
              "classroom_id": string,"classroom_name": string,"cohort_id": string,"cohort_label": string,"end_date": string,"ended": boolean,"hub_id": string,"needs_schedule": boolean,"needs_tutor": boolean,"past_sessions": number,"primary_tutor_id": string,"primary_tutor_name": string,"program_id": string,"start_date": string,"status": string
            }[]
                           },
"list_crm_owners":
{ Args: Record<PropertyKey, never>; Returns: {
              "email": string,"full_name": string,"user_id": string
            }[]
                           },
"list_dropout_cases":
{ Args: { "p_status"?: string }; Returns: Json
                           },
"list_outstanding_invoices":
{ Args: { "p_only_overdue"?: boolean }; Returns: {
              "amount_paid": number,"cohort_label": string,"days_overdue": number,"earliest_overdue_date": string,"email": string,"enrollment_id": string,"full_name": string,"invoice_id": string,"invoice_number": string,"invoice_status": string,"is_overdue": boolean,"next_due_date": string,"outstanding": number,"phone": string,"program_name": string,"total_amount": number
            }[]
                           },
"list_scholarships":
{ Args: { "p_include_revoked"?: boolean }; Returns: Json
                           },
"list_staff_users":
{ Args: Record<PropertyKey, never>; Returns: {
              "classrooms": (string)[],"email": string,"full_name": string,"user_id": string
            }[]
                           },
"log_payment_followup":
{ Args: { "p_enrollment_id": string,"p_kind": string,"p_note"?: string,"p_promised_amount"?: number,"p_promised_date"?: string }; Returns: string
                           },
"mark_attendance":
{ Args: { "p_code": string,"p_student_lat"?: number,"p_student_lng"?: number }; Returns: {
              "attendance_status": string,
"classroom_id": string,
"cohort_id": string | null,
"distance_metres": number | null,
"enrollment_id": string | null,
"geofence_passed": boolean | null,
"hub_id": string,
"id": string,
"lesson_id": string | null,
"marked_at": string,
"method": string,
"schedule_id": string | null,
"session_id": string,
"student_id": string,
"student_lat": number | null,
"student_lng": number | null
            }
                          SetofOptions: {
        from: "*"
        to: "attendance_records"
        isOneToOne: true
        isSetofReturn: false
      } },
"move_dropout_to_cohort":
{ Args: { "p_case_id": string,"p_cohort_id": string }; Returns: undefined
                           },
"my_classroom_staff_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_cohort_edit_cohort_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_cohort_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_enrollment_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_invoice_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_issuable_cohort_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_issuable_enrollment_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_organization_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_paused_enrollments":
{ Args: Record<PropertyKey, never>; Returns: {
              "due_date": string,"enrollment_id": string,"invoice_id": string,"outstanding": number,"program_id": string,"program_name": string
            }[]
                           },
"my_permitted_classroom_ids":
{ Args: { "p_flag": string }; Returns: (string)[]
                           },
"my_read_classroom_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_schedulable_cohort_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_staff_classroom_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_staff_cohort_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_staff_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_staff_program_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_staff_record_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_student_classroom_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_teaching_classroom_ids":
{ Args: Record<PropertyKey, never>; Returns: (string)[]
                           },
"my_whatsapp_consent":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"name_match_score":
{ Args: { "p_bank_text": string,"p_person": string }; Returns: number
                           },
"next_hub_counter":
{ Args: { "p_name": string }; Returns: number
                           },
"next_invoice_number":
{ Args: Record<PropertyKey, never>; Returns: string
                           },
"notify_users":
{ Args: { "p_entity_id"?: string,"p_hub_id"?: string,"p_link"?: string,"p_message": string,"p_title": string,"p_type": string,"p_user_ids": (string)[] }; Returns: number
                           },
"onboarding_due_at":
{ Args: { "p_delay_days": number,"p_started_at": string,"p_time_zone": string }; Returns: string
                           },
"overdue_escalations_due":
{ Args: { "p_hub_id"?: string }; Returns: {
              "access_paused": boolean,"amount": number,"days_overdue": number,"due_date": string,"enrollment_id": string,"guardian_name": string,"guardian_phone": string,"installment_id": string,"invoice_id": string,"pause_date": string,"stage_day": number
            }[]
                           },
"payment_access_paused":
{ Args: { "p_enrollment_id": string }; Returns: boolean
                           },
"payment_reminder_holds":
{ Args: { "p_enrollment_ids": (string)[] }; Returns: string[]
                           },
"update_hub_settings":
{ Args: { "p_patch": Json }; Returns: undefined
                           },
"post_recurring_expense":
{ Args: { "p_id": string,"p_payment_date"?: string }; Returns: string
                           },
"post_recurring_income":
{ Args: { "p_id": string,"p_payment_date"?: string }; Returns: string
                           },
"preview_digest_audience":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"promote_staff_to_admin":
{ Args: { "p_user_id": string }; Returns: undefined
                           },
"recalculate_lead_score":
{ Args: { "p_lead_id": string }; Returns: {
              "consent_source": string | null,
"consented_at": string | null,
"converted_at": string | null,
"created_at": string,
"email": string | null,
"enrollment_id": string | null,
"full_name": string,
"hub_id": string,
"id": string,
"lifecycle_status": string,
"marketing_consent": boolean,
"next_follow_up_at": string | null,
"normalized_email": string | null,
"owner_id": string | null,
"phone": string | null,
"program_interest_id": string | null,
"qualification": string,
"qualification_override": string | null,
"qualification_override_reason": string | null,
"referral_detail": string | null,
"score": number,
"source_detail": string | null,
"source_id": string | null,
"suppressed_at": string | null,
"suppression_reason": string | null,
"updated_at": string,
"utm_campaign": string | null,
"utm_content": string | null,
"utm_medium": string | null,
"utm_source": string | null
            }
                          SetofOptions: {
        from: "*"
        to: "crm_leads"
        isOneToOne: true
        isSetofReturn: false
      } },
"record_activity":
{ Args: { "p_category": string,"p_classroom_id": string,"p_cohort_id": string,"p_details"?: Json,"p_entity_id": string,"p_entity_type": string,"p_event_type": string,"p_hub_id": string,"p_summary": string }; Returns: undefined
                           },
"record_email_event":
{ Args: { "p_message_id": string,"p_permanent"?: boolean,"p_type": string }; Returns: string
                           },
"record_lead_score_event":
{ Args: { "p_event_type": string,"p_external_key"?: string,"p_lead_id": string }; Returns: undefined
                           },
"record_payment_escalation":
{ Args: { "p_enrollment_id": string,"p_installment_id": string,"p_stage_day": number }; Returns: undefined
                           },
"refresh_student_risk_flags":
{ Args: { "p_hub_id"?: string }; Returns: number
                           },
"reject_invoice_change":
{ Args: { "p_reason"?: string,"p_request_id": string }; Returns: undefined
                           },
"reject_staff_invoice":
{ Args: { "p_id": string,"p_reason"?: string }; Returns: undefined
                           },
"remind_cohort_setup_gaps":
{ Args: { "p_hub_id"?: string }; Returns: number
                           },
"remove_student_from_cohort":
{ Args: { "p_id": string }; Returns: undefined
                           },
"request_certificate":
{ Args: { "p_enrollment_id": string,"p_note"?: string,"p_student_name": string }; Returns: Json
                           },
"request_invoice_change":
{ Args: { "p_action": string,"p_invoice_id": string,"p_payload": Json }; Returns: string
                           },
"resolve_dropout_case":
{ Args: { "p_case_id": string,"p_note": string,"p_status": string }; Returns: undefined
                           },
"revoke_activity_report_access":
{ Args: { "p_viewer_id": string }; Returns: undefined
                           },
"revoke_admin":
{ Args: { "p_email": string }; Returns: undefined
                           },
"revoke_certificate":
{ Args: { "p_certificate_id": string,"p_reason": string }; Returns: undefined
                           },
"revoke_scholarship":
{ Args: { "p_reason": string,"p_scholarship_id": string }; Returns: undefined
                           },
"run_cohort_graduation_sweep":
{ Args: { "p_hub_id"?: string }; Returns: undefined
                           },
"run_hub_daily_jobs":
{ Args: { "p_now"?: string }; Returns: number
                           },
"seed_crm_defaults":
{ Args: Record<PropertyKey, never>; Returns: undefined
                           },
"set_graduation_override":
{ Args: { "p_cohort_student_id": string,"p_reason"?: string,"p_status": string }; Returns: undefined
                           },
"set_hub_secret":
{ Args: { "p_hub_id": string,"p_name": string,"p_value": string }; Returns: undefined
                           },
"set_my_whatsapp_consent":
{ Args: { "p_guardian": boolean,"p_whatsapp": boolean }; Returns: number
                           },
"staff_mark_attendance_manual":
{ Args: { "p_session_id": string,"p_status"?: string,"p_student_id": string }; Returns: {
              "attendance_status": string,
"classroom_id": string,
"cohort_id": string | null,
"distance_metres": number | null,
"enrollment_id": string | null,
"geofence_passed": boolean | null,
"hub_id": string,
"id": string,
"lesson_id": string | null,
"marked_at": string,
"method": string,
"schedule_id": string | null,
"session_id": string,
"student_id": string,
"student_lat": number | null,
"student_lng": number | null
            }
                          SetofOptions: {
        from: "*"
        to: "attendance_records"
        isOneToOne: true
        isSetofReturn: false
      } },
"staff_user_ids":
{ Args: { "p_staff_id": string }; Returns: (string)[]
                           },
"start_due_digests":
{ Args: { "p_hub_id"?: string }; Returns: number
                           },
"stop_recurring_income":
{ Args: { "p_id": string }; Returns: undefined
                           },
"submit_enrollment_fields":
{ Args: { "p_enrollment_id": string,"p_fields": Json }; Returns: undefined
                           },
"submit_public_enrollment":
{ Args: { "p_cohort_id"?: string,"p_email": string,"p_full_name": string,"p_payment_evidence_url": string,"p_phone": string,"p_program_id": string,"p_slug": string,"p_total_amount": number }; Returns: string
                           },
"suggest_bank_matches":
{ Args: { "p_day_window"?: number,"p_installment_id": string }; Returns: {
              "amount": number,"bank_transaction_id": string,"days_from_due": number,"name_similarity": number,"narration": string,"occurred_at": string,"payer": string
            }[]
                           },
"suppress_email":
{ Args: { "p_email": string,"p_hub_id": string,"p_reason": string,"p_source": string }; Returns: undefined
                           },
"switch_enrollment_program":
{ Args: { "p_enrollment_id": string,"p_reason"?: string,"p_to_cohort_id"?: string,"p_to_program_id": string }; Returns: undefined
                           },
"switch_student_classroom":
{ Args: { "p_from_classroom_id": string,"p_reason"?: string,"p_student_id": string,"p_to_classroom_id": string,"p_to_cohort_id"?: string }; Returns: undefined
                           },
"unreconciled_bank_credits":
{ Args: { "p_from": string,"p_to": string }; Returns: {
              "amount": number,"id": string,"narration": string,"occurred_at": string,"payer": string
            }[]
                           },
"unsubscribe_email":
{ Args: { "p_email": string,"p_hub_id": string,"p_source"?: string }; Returns: undefined
                           },
"upsert_crm_lead":
{ Args: { "p_email"?: string,"p_full_name": string,"p_marketing_consent"?: boolean,"p_metadata"?: Json,"p_phone"?: string,"p_qualification"?: string,"p_source_slug"?: string }; Returns: {
              "consent_source": string | null,
"consented_at": string | null,
"converted_at": string | null,
"created_at": string,
"email": string | null,
"enrollment_id": string | null,
"full_name": string,
"hub_id": string,
"id": string,
"lifecycle_status": string,
"marketing_consent": boolean,
"next_follow_up_at": string | null,
"normalized_email": string | null,
"owner_id": string | null,
"phone": string | null,
"program_interest_id": string | null,
"qualification": string,
"qualification_override": string | null,
"qualification_override_reason": string | null,
"referral_detail": string | null,
"score": number,
"source_detail": string | null,
"source_id": string | null,
"suppressed_at": string | null,
"suppression_reason": string | null,
"updated_at": string,
"utm_campaign": string | null,
"utm_content": string | null,
"utm_medium": string | null,
"utm_source": string | null
            }
                          SetofOptions: {
        from: "*"
        to: "crm_leads"
        isOneToOne: true
        isSetofReturn: false
      } },
"upsert_enrollment_target":
{ Args: { "p_month": string,"p_notes"?: string,"p_target_count": number }; Returns: undefined
                           },
"verify_certificate":
{ Args: { "p_code": string }; Returns: Json
                           }
          }
          Enums: {
            [_ in never]: never
          }
          CompositeTypes: {
            [_ in never]: never
          }
        }
}

type DatabaseWithoutInternals = Omit<Database, '__InternalSupabase'>

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
  ? (DefaultSchema["Tables"] & DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
      Row: infer R
    }
    ? R
    : never
  : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Insert: infer I
    }
    ? I
    : never
  : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Update: infer U
    }
    ? U
    : never
  : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never
> = DefaultSchemaEnumNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
  ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
  : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never
> = PublicCompositeTypeNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
  ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
  : never

export const Constants = {
  "graphql_public": {
          Enums: {
            
          }
        },"public": {
          Enums: {
            
          }
        }
} as const

