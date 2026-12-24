//
//  Assembly.swift
//  Pods
//
//  Created by Mark Robert Masterson on 11/17/19.
//

import UIKit
import TUSKit

public class Assembly: APIObject {

    var numberOfFiles: Int?
    
    internal var tusUpload: TUSUpload?
    public var assemblyURL: String?

    
    internal var steps: NSMutableDictionary = [:]
    internal var custom: NSMutableDictionary = [:]
    internal var presigned: (params: String, signature: String)?

    
    public override init() {
        //
    }
    
    
    
    public func addFile(withPathURL: URL) {
        tusUpload = TUSUpload(withId: withPathURL.deletingPathExtension().lastPathComponent, andFilePathURL: withPathURL, andFileType: withPathURL.pathExtension)
    }

    
    public func addStep(name: String, options: [String: Any]) {
        steps[name] = options
    }
    
    public func addCustomParam(key: String, dictionary: [String: Any]) {
        custom[key] = dictionary
    }
    
    public func addCustomParam(key: String, string: String) {
        custom[key] = string
    }
    
    /// Sends `params` and `signature` exactly as given, for when a server holds the auth secret.
    /// The configured key, steps and custom params are then ignored: adding any of them would break the signature.
    public func setPresigned(params: String, signature: String) {
        presigned = (params, signature)
    }
    
    @available(*, deprecated, renamed: "create")
    public func save() {
        Transloadit.shared.invoke(assembly: self)
    }
    
    public func create() {
        Transloadit.shared.invoke(assembly: self)
    }
    
}
