import {hasPermission,type Staff} from "@/lib/access";
export function PermissionGate({staff,code,scopeId=null,children}:{staff:Staff;code:string;scopeId?:string|null;children:React.ReactNode}){
 return hasPermission(staff,code,scopeId)?<>{children}</>:null;
}
