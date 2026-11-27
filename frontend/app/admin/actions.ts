"use server";
import {revalidatePath} from "next/cache";
import {requireStaff,readTokens} from "@/lib/staff-auth";
import {hasPermission} from "@/lib/access";
import {adminRequest} from "@/lib/gateway";
export async function readNotification(_: {message?:string},data:FormData):Promise<{message?:string}>{
 const staff=await requireStaff();const id=data.get("id");
 if(!hasPermission(staff,"communications.notifications")||typeof id!=="string"||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id))return {message:"Action unavailable."};
 const {access_token}=await readTokens();const result=await adminRequest(access_token,"mark_notification_read",{id});
 if(result.status!=="ok"||!result.data||typeof result.data!=="object"||!("read" in result.data)||result.data.read!==true)return {message:"Notification could not be updated."};
 revalidatePath("/admin");revalidatePath("/admin/notifications");return {message:"Marked as read."};
}
