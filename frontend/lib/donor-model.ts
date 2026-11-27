export type Row=Record<string,string|number|boolean|null>;
export type DonorSession={status:"ready"|"registration_required"|"link_required"|"mfa_required"|"signed_out"|"denied"|"unavailable";display_name?:string};
export type DonorData={profile:Row;totals:Row[];donations:Row[];attempts:Row[];receipts:Row[];recurring:Row[];campaigns:Row[];notifications:Row[]};
export type LinkReview={id:string;donor_id:string;user_id:string;status:string;created_at:string;own:boolean;fingerprint:string;material:{name:string;email:string;kind:string;donor_id:string;user_id:string}|null};
