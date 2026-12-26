import Foundation

/// Active AWS profile/region shared with clients whose protocol methods omit session args.
public final class ClientSession: @unchecked Sendable {
    private let lock = NSLock()
    private var _profileName: String
    private var _regionId: String

    public init(profileName: String = "clinic-ops", regionId: String = "us-east-1") {
        self._profileName = profileName
        self._regionId = regionId
    }

    public var profileName: String {
        get { lock.lock(); defer { lock.unlock() }; return _profileName }
        set { lock.lock(); _profileName = newValue; lock.unlock() }
    }

    public var regionId: String {
        get { lock.lock(); defer { lock.unlock() }; return _regionId }
        set { lock.lock(); _regionId = newValue; lock.unlock() }
    }
}
