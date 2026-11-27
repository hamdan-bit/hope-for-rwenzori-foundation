export type Permission={code:string;scope_id:string|null};
export type Staff={status:"ready";display_name:string;roles:{code:string;name:string;scope_id:string|null}[];permissions:Permission[]};
export type StaffSession=Staff|{status:"mfa_required"}|{status:"signed_out"|"denied"|"unavailable"};
export function hasPermission(staff:Staff,code:string,scopeId:string|null=null){
 return staff.permissions.some(p=>p.code===code&&(p.scope_id===null||p.scope_id===scopeId));
}
// Only exact global capabilities enable global module navigation. Scoped assistance
// is deliberately a separate module; the backend derives project from enrolment.
const globalModules:Record<string,string[]>={
 pages:["cms.edit","cms.review","cms.publish","publishing.review","publishing.withdraw"],
 homepage:["cms.edit","cms.review","cms.publish","publishing.review","publishing.withdraw"],
 articles:["cms.edit","cms.review","cms.publish","publishing.review","publishing.withdraw"],
 stories:["cms.edit","cms.review","cms.publish","publishing.review","publishing.withdraw"],
 navigation:["cms.edit","cms.review","cms.publish","publishing.review","publishing.withdraw"],
 seo:["cms.edit","cms.review","cms.publish"],
 media:["media.manage","media.inspect"],
 sliders:["fundraising.edit","fundraising.publish","publishing.review","publishing.withdraw"],
 campaigns:["fundraising.edit","fundraising.publish","publishing.review","publishing.withdraw"],
 partners:["publishing.partner","publishing.review","publishing.withdraw"],
 beneficiaries:["consent.withdraw"],
 volunteers:["people.volunteer_approve"],
 donors:["fundraising.donors"],donations:["fundraising.record","finance.transactions","finance.post_verified"],transactions:["finance.transactions","finance.post_verified"],receipts:["finance.transactions"],accounts:["finance.ledger"],"financial-periods":["finance.ledger","finance.post_verified","finance.reporting","finance.budget","finance.budget_approve","finance.reconcile"],ledger:["finance.ledger"],budgets:["finance.budget","finance.budget_approve"],expenses:["finance.expense_approve","finance.expense_request"],grants:["finance.grants"],reconciliation:["finance.reconcile","finance.ledger"],"financial-reports":["finance.reporting"],
 "impact-reports":["analytics.publish","publishing.review","publishing.withdraw"],
 notifications:["communications.notifications"]
};
export function canAccess(staff:Staff,module:string):boolean {
 if(module==="overview")return true;
 if(module==="assistance")return staff.permissions.some(p=>p.code==="beneficiary.record_assistance");
 return (globalModules[module]??[]).some(code=>hasPermission(staff,code));
}
