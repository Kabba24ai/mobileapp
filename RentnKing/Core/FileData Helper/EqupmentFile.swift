//
//  Equpment.swift
//  RentnKing
//
//  Created by Jigar Khatri on 23/12/25.
//

import UIKit
import ObjectMapper


struct EquipmentParameater: Codable {
    var type : String?
    var search : String?
    var store_id : String?
    var currently_assigned : Int?
    var category : String?
    var status : String?
    /// The product's unique id (Rental Ready only). nil leaves it out: servers before 2026-12-18 do not know it.
    var product : String?
    var page : String?
    var per_page : String = "\(Application.PageOrderLimit)"
}

// MARK: - Get Equipment List
// `failure` (optional, 2026-12-18): called when Kabba gave no usable answer. Callers without it see no difference.
func getEquipmentList(strType : String = "Checklist", int_assigned: Int = 1, strstoreid: String = "", failure: (() -> Void)? = nil, completion: @escaping ([MachineModel]) -> Void) {
    
    if !getEquipmentData(strType: strType).isEmpty {
        completion(getEquipmentData(strType: strType))
    }
    
    CallAPIforGetEquipmentList(EquipmentParameater: EquipmentParameater(type: strType, search: "", store_id: strstoreid, currently_assigned: int_assigned), failure: failure) { isSaved in
        if isSaved {
            completion(getEquipmentData(strType: strType))
        } else if getEquipmentData(strType: strType).isEmpty {
            // Offline / failed refresh: keep the list the caller was already given (Dispatch
            // offline Phase 4) — [] only when there is no cached list at all.
            completion([])
        }
    }
}

func getFilterEquipmentList(strType : String = "Checklist", str_search: String? = "", str_store_id: String = "", int_assigned: Int = 1, str_category: String = "", str_status: String = "", str_product: String? = nil, pageCount: Int = 1, failure: (() -> Void)? = nil, completion: @escaping ([MachineModel]) -> Void) {
        
    var strCategoryValue = str_category
    if str_category == "0" {
        strCategoryValue = ""
    }
    
    CallAPIforGetEquipmentListWithSearch(EquipmentParameater: EquipmentParameater(type: strType, search: str_search, store_id: str_store_id, currently_assigned: int_assigned, category: strCategoryValue, status: str_status, product: str_product, page: "\(pageCount)"), failure: failure) { arr_data in
        if arr_data.count != 0 {
            completion(arr_data)
        } else {
            completion([])
        }
    }
}



func getEquipmentData(strType : String = "Checklist") -> [MachineModel] {
    if let arr = SDKUserDefault.getMappableArray(MachineModel.self, for: strType == "RentalReady" ? kFileStorageName.kERentalReadyList.rawValue : kFileStorageName.kEquipmentList.rawValue) {
        return arr
    }
    return []
}


func CallAPIforGetEquipmentList(EquipmentParameater : EquipmentParameater, failure: (() -> Void)? = nil, completion: @escaping (Bool) -> Void) {

    guard var parameater = try? EquipmentParameater.asDictionary() else {
        showAlertMessage(strMessage: str.invalidRequestParamater)
        return
    }
    let tenant = KabbaTenantScope.currentKey   // the company this request is for (Dispatch offline Phase 4, Amendment B)
    
    //Declaration URL
    var strURL = "\(Url.equipmentList.absoluteString!)"

    if EquipmentParameater.type == "RentalReady" {
        strURL = "\(Url.equipmentRentalReadyList.absoluteString!)"
        parameater.removeValue(forKey: "type")
    }
    
    //Create object for webservicehelper and start to call method
    let webHelper = WebServiceHelper()
    webHelper.methodType = "post"
    webHelper.strURL = strURL
    webHelper.dictType = parameater
    webHelper.dictHeader = NSDictionary()
    webHelper.showLogForCallingAPI = true
    webHelper.serviceWithAlert = true
    webHelper.indicatorShowOrHide = false
    webHelper.callAPIwithCompletation { data, arr, isDic, error in
        
        if data?.getStringForID(key: "success") == "1" {
            if let arrData = data?["equipment"] as? NSArray {
                
                var arrData = Mapper<MachineModel>().mapArray(JSONArray: arrData as! [[String : Any]])
                
                if EquipmentParameater.type != "RentalReady" {
                    arrData = arrData.sorted(by: { $0.equipment_name ?? "" < $1.equipment_name ?? "" })
                }
                
                //SAVE ARRAY
                SDKUserDefault.saveMappableArray(arrData, for: EquipmentParameater.type == "RentalReady" ? kFileStorageName.kERentalReadyList.rawValue : kFileStorageName.kEquipmentList.rawValue, tenantKey: tenant)
                completion(true)
                return
            }
        }
        failure?()
    }
}


func CallAPIforGetEquipmentListWithSearch(EquipmentParameater : EquipmentParameater, failure: (() -> Void)? = nil, completion: @escaping ([MachineModel]) -> Void) {

    guard var parameater = try? EquipmentParameater.asDictionary() else {
        showAlertMessage(strMessage: str.invalidRequestParamater)
        return
    }
    let tenant = KabbaTenantScope.currentKey   // the company this request is for (Dispatch offline Phase 4, Amendment B)
    
    //Declaration URL
    var strURL = "\(Url.equipmentList.absoluteString!)"
    
    if EquipmentParameater.type == "RentalReady" {
        parameater.removeValue(forKey: "type")
        strURL = "\(Url.equipmentRentalReadyList.absoluteString!)"
    }
    else {
        parameater.removeValue(forKey: "status")
        parameater.removeValue(forKey: "category")
    }
    
    let strStoreID = parameater["store_id"] as? String ?? ""
    if strStoreID == "0" {
        parameater["store_id"] = ""
    }
    
    print("API URL====>>\(strURL)\n\nParams:=====>>\(parameater)")

    //Create object for webservicehelper and start to call method
    let webHelper = WebServiceHelper()
    webHelper.methodType = "post"
    webHelper.strURL = strURL
    webHelper.dictType = parameater
    webHelper.dictHeader = NSDictionary()
    webHelper.showLogForCallingAPI = true
    webHelper.serviceWithAlert = true
    webHelper.indicatorShowOrHide = false
    webHelper.callAPIwithCompletation { data, arr, isDic, error in
        
        
        if data?.getStringForID(key: "success") == "1" {
            if let arrData = data?["equipment"] as? NSArray {
                
                var arrData = Mapper<MachineModel>().mapArray(JSONArray: arrData as! [[String : Any]])
                
                if EquipmentParameater.type != "RentalReady" {
                    arrData = arrData.sorted(by: { $0.equipment_name ?? "" < $1.equipment_name ?? "" })
                }

                
                //SAVE ARRAY ONLY STORE SELECTED CASE ONLY//
                if (EquipmentParameater.store_id ?? "") != "" {
                    
                    //SAVE ARRAY
                    SDKUserDefault.saveMappableArray(arrData, for: EquipmentParameater.type == "RentalReady" ? kFileStorageName.kERentalReadyList.rawValue : kFileStorageName.kEquipmentList.rawValue, tenantKey: tenant)
                    
                }
                        
                completion(arrData)
                return
            }
        }
        failure?()
    }
}




// MARK: - Get Store List

func getStoreList(completion: @escaping ([StoreModel]) -> Void) {
    if !getStoreListData().isEmpty {
        completion(getStoreListData())
    }
    
    CallAPIforStoreList { isSaved in
        if isSaved {
            completion(getStoreListData())
        } else if getStoreListData().isEmpty {
            // Offline / failed refresh: keep the list the caller was already given (Dispatch
            // offline Phase 4) — [] only when there is no cached list at all.
            completion([])
        }
    }
}

func getStoreListData() -> [StoreModel] {
    if let arr = SDKUserDefault.getMappableArray(StoreModel.self, for: kFileStorageName.kStoreList.rawValue) {
        return arr
    }
    return []
}

func CallAPIforStoreList(completion: @escaping (Bool) -> Void) {
    let tenant = KabbaTenantScope.currentKey   // the company this request is for (Dispatch offline Phase 4, Amendment B)

    //Declaration URL
    let strURL = "\(Url.getStores.absoluteString!)"
   
    //Create object for webservicehelper and start to call method
    let webHelper = WebServiceHelper()
    webHelper.methodType = "get"
    webHelper.strURL = strURL
    webHelper.dictType = [:]
    webHelper.dictHeader = NSDictionary()
    webHelper.showLogForCallingAPI = true
    webHelper.serviceWithAlert = true
    webHelper.indicatorShowOrHide = false
    webHelper.callAPIwithCompletation { data, arr, isDic, error in
        
        if data?.getStringForID(key: "success") == "1" {
            if let arrData = data?["stores"] as? NSArray {
                
                let arr = Mapper<StoreModel>().mapArray(JSONArray: arrData as! [[String : Any]])
                
                //SAVE ARRAY
                SDKUserDefault.saveMappableArray(arr, for: kFileStorageName.kStoreList.rawValue, tenantKey: tenant)
                completion(true)
            }
        }
    }
}




// MARK: - Get Customer List

struct CustomerParameater: Codable {
    var page : Int?
    var per_page : Int?
    var tag : String?
    var tax_status : String?
    var search_name : String?
}

func getCustomerList(page: Int,
                     perPage: Int,
                     search_name: String = "", completion: @escaping ([CustomerModel]) -> Void) {
    
    if !getCustomerData().isEmpty {
        completion(getCustomerData())
    }
    
    let param = CustomerParameater(
           page: page,
           per_page: perPage,
           search_name: search_name
    )

    
    CallAPIforGetCustomerList(CustomerParameater: param) { arrData in
        if page == 1 {
            //SAVE ARRAY
            SDKUserDefault.saveMappableArray(arrData, for: kFileStorageName.kCustomerList.rawValue)
            
            completion(getCustomerData())
        }
        else {
            completion(arrData)
        }
        
    }
}



func getCustomerData() -> [CustomerModel] {
    if let arr = SDKUserDefault.getMappableArray(CustomerModel.self, for: kFileStorageName.kCustomerList.rawValue) {
        return arr
    }
    return []
}


func CallAPIforGetCustomerList(CustomerParameater : CustomerParameater, completion: @escaping ([CustomerModel]) -> Void) {

    guard let parameater = try? CustomerParameater.asDictionary() else {
        showAlertMessage(strMessage: str.invalidRequestParamater)
        return
    }
    
    //Declaration URL
    let strURL = "\(Url.customerList.absoluteString!)"

    //Create object for webservicehelper and start to call method
    let webHelper = WebServiceHelper()
    webHelper.methodType = "post"
    webHelper.strURL = strURL
    webHelper.dictType = parameater
    webHelper.dictHeader = NSDictionary()
    webHelper.showLogForCallingAPI = true
    webHelper.serviceWithAlert = true
    webHelper.indicatorShowOrHide = false
    webHelper.callAPIwithCompletation { data, arr, isDic, error in
        
        if let dic_response = data {
            
            print("Customer Data Response====>>>")
            print(dic_response)
            
            if dic_response.getStringForID(key: "success") == "1" {
                if let arrData = dic_response["customers"] as? NSArray {
                    
                    let arrData = Mapper<CustomerModel>().mapArray(JSONArray: arrData as! [[String : Any]])

                    completion(arrData)
                }
            }
            
        }

    }
    
    
}
