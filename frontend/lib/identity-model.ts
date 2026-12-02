export type StaffChange={id:string;target_user:string;operation:string;role:string|null;scope_id:string|null;display_name:string|null;approval_ref:string;status:string;fingerprint:string;requested_at:string;reviewed_at:string|null;own:boolean;self_target:boolean};
export type IdentityData={users:{id:string;display_name:string;status:string;roles:{role:string;scope_id:string|null}[]}[];roles:{code:string;name:string;scoped:boolean}[];scopes:{id:string;project_id:string}[];requests:StaffChange[]};

export type ProvisioningRequest={id:string;email:string;display_name:string;role:string;scope_id:string|null;approval_ref:string;status:'pending'|'approved'|'rejected';fingerprint:string;requested_at:string;reviewed_at:string|null;own:boolean};
