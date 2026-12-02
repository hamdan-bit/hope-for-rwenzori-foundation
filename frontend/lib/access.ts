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
 "donor-links":["fundraising.link_request","fundraising.link_review"],donors:["fundraising.donors"],donations:["fundraising.record","finance.transactions","finance.post_verified"],transactions:["finance.transactions","finance.post_verified"],receipts:["finance.transactions"],accounts:["finance.ledger"],"financial-periods":["finance.ledger","finance.post_verified","finance.reporting","finance.budget","finance.budget_approve","finance.reconcile"],ledger:["finance.ledger"],budgets:["finance.budget","finance.budget_approve"],expenses:["finance.expense_approve","finance.expense_request"],grants:["finance.grants"],reconciliation:["finance.reconcile","finance.ledger"],"financial-reports":["finance.reporting"],
 "impact-reports":["analytics.publish","publishing.review","publishing.withdraw"],
 notifications:["communications.notifications"]
};
export function canAccess(staff:Staff,module:string):boolean {
 if(module==="overview")return true;
 if(module==="users")return hasPermission(staff,"iam.staff_request")||hasPermission(staff,"iam.staff_review");
 const ac:Record<string,string[]>={"analytics":["analytics.observe","analytics.review","analytics.reporting","analytics.manage"],"indicators":["analytics.manage","analytics.observe","analytics.review","analytics.reporting"],"reporting-periods":["analytics.manage","analytics.observe","analytics.review","analytics.reporting"],"observations":["analytics.manage","analytics.observe","analytics.review","analytics.reporting"],"impact-reports":["analytics.manage","analytics.observe","analytics.review","analytics.reporting","analytics.publish","publishing.review","publishing.withdraw"],"enquiries":["communications.enquiries"],"newsletter":["communications.subscriptions"],"email-templates":["communications.templates","communications.template_review"],"message-queue":["communications.queue"]};
 if(Object.hasOwn(ac,module)){return ac[module].some(p=>["analytics.observe","analytics.review"].includes(p)?staff.permissions.some(x=>x.code===p&&x.scope_id!==null):hasPermission(staff,p));}
 const op:Record<string,string[]>={"programmes":["operations.manage"],"projects":["operations.manage","operations.project","beneficiary.intake","beneficiary.record_assistance","beneficiary.scholarship_review"],"communities":["operations.manage","operations.project","beneficiary.intake","beneficiary.record_assistance","beneficiary.scholarship_review"],"activities":["operations.manage","operations.project","beneficiary.record_assistance","beneficiary.intake","beneficiary.scholarship_review"],"beneficiaries":["beneficiary.intake","beneficiary.safeguard","operations.manage","operations.project","beneficiary.record_assistance","beneficiary.scholarship_review"],"enrolments":["beneficiary.intake","beneficiary.record_assistance","beneficiary.scholarship_review"],"guardians":["beneficiary.safeguard","beneficiary.intake"],"consents":["beneficiary.safeguard","consent.withdraw"],"scholarships":["beneficiary.intake","beneficiary.scholarship_review","beneficiary.record_assistance"],"assistance":["beneficiary.record_assistance","beneficiary.intake","beneficiary.scholarship_review","operations.manage","operations.project"],"staff":["people.hr"],"departments":["people.hr"],"volunteers":["people.volunteer_approve","people.volunteer_manage"],"partners":["partnerships.manage","partnerships.review","publishing.partner"],"grant-workflows":["partnerships.manage","partnerships.review","publishing.partner"]};
 if(Object.hasOwn(op,module)){const scoped=["operations.project","beneficiary.intake","beneficiary.record_assistance","beneficiary.scholarship_review"];return op[module].some(p=>scoped.includes(p)?staff.permissions.some(x=>x.code===p&&x.scope_id!==null):hasPermission(staff,p));}
 if(module==="assistance")return staff.permissions.some(p=>p.code==="beneficiary.record_assistance");
 return Object.hasOwn(globalModules,module)&&globalModules[module].some(code=>hasPermission(staff,code));
}
