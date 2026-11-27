export const groups=[
 {name:"Workspace",items:[["overview","Overview"],["analytics","Analytics"],["tasks","Tasks"],["notifications","Notifications"]]},
 {name:"Website Studio",items:[["homepage","Homepage Builder"],["sliders","Campaign Slider"],["pages","Pages"],["articles","Articles"],["stories","Stories"],["media","Media Library"],["navigation","Navigation"],["seo","SEO"]]},
 {name:"Fundraising & Finance",items:[["campaigns","Campaigns"],["donations","Donations"],["donors","Donors"],["transactions","Transactions"],["receipts","Receipts"],["accounts","Chart of Accounts"],["financial-periods","Financial Periods"],["ledger","Double-entry Ledger"],["reconciliation","Reconciliation"],["budgets","Budgets"],["expenses","Expenses"],["grants","Grants"]]},
 {name:"Foundation Operations",items:[["programmes","Programmes"],["projects","Projects"],["activities","Activities"],["beneficiaries","Beneficiaries"],["assistance","Project Assistance"],["volunteers","Volunteers"],["staff","Staff"],["partners","Partners"]]},
 {name:"Reporting & Communication",items:[["impact-reports","Impact Reports"],["financial-reports","Financial Reports"],["newsletter","Newsletter"],["enquiries","Enquiries"],["documents","Documents"]]},
 {name:"System",items:[["users","Users & Roles"],["audit","Audit Logs"],["integrations","Integrations"],["settings","Settings"]]}
];
export function workspace(id:string){return groups.flatMap(g=>g.items.map(([key,label])=>({key,label,group:g.name}))).find(x=>x.key===id);}
